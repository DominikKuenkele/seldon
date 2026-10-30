use std::{cmp::Reverse, sync::Arc};

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::error::StorageError,
    entities::item::{DeleteOutcome, ItemCandidate, ItemSuggestion},
    libs::text::search_key,
};

const SEARCH_LIMIT: usize = 20;
const CANDIDATE_LIMIT: i64 = 2_000;

#[async_trait]
pub trait ItemRepository: Send + Sync {
    /// The most recently used first, at most `limit`.
    async fn candidates_used_by(
        &self,
        user_id: Uuid,
        exclude_active_in_basket: Option<Uuid>,
        limit: i64,
    ) -> Result<Vec<ItemCandidate>, StorageError>;
    async fn delete_history_unless_active(
        &self,
        user_id: Uuid,
        item_id: Uuid,
    ) -> Result<u64, StorageError>;
    async fn is_active_for(&self, user_id: Uuid, item_id: Uuid) -> Result<bool, StorageError>;
}

pub struct Handler {
    repository: Arc<dyn ItemRepository>,
}

impl Handler {
    pub fn new(repository: Arc<dyn ItemRepository>) -> Self {
        Self { repository }
    }

    /// Only from the user's own baskets, never shared shops' graphs: nobody sees items
    /// from baskets they can't access.
    #[tracing::instrument(skip_all, fields(%user_id, results = tracing::field::Empty))]
    pub async fn search(
        &self,
        user_id: Uuid,
        query: &str,
        basket_id: Option<Uuid>,
    ) -> Result<Vec<ItemSuggestion>, StorageError> {
        let query_key = search_key(query);
        if query_key.is_empty() {
            return Ok(vec![]);
        }
        let candidates = self
            .repository
            .candidates_used_by(user_id, basket_id, CANDIDATE_LIMIT)
            .await?;
        let suggestions = rank(&query_key, candidates);
        tracing::Span::current().record("results", suggestions.len());
        Ok(suggestions)
    }

    #[tracing::instrument(skip_all, fields(%user_id))]
    pub async fn delete(
        &self,
        user_id: Uuid,
        item_id: Uuid,
    ) -> Result<DeleteOutcome, StorageError> {
        if self
            .repository
            .delete_history_unless_active(user_id, item_id)
            .await?
            > 0
        {
            return Ok(DeleteOutcome::Deleted);
        }
        Ok(if self.repository.is_active_for(user_id, item_id).await? {
            DeleteOutcome::InUse
        } else {
            DeleteOutcome::NotFound
        })
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
enum MatchTier {
    NameStart,
    WordStart,
    InsideWord,
}

fn match_tier(query_key: &str, name: &str) -> Option<MatchTier> {
    let key = search_key(name);
    if key.starts_with(query_key) {
        return Some(MatchTier::NameStart);
    }
    let starts_a_word = key.match_indices(query_key).any(|(index, _)| {
        key[..index]
            .chars()
            .next_back()
            .is_some_and(|before| before == ' ' || before == '-')
    });
    if starts_a_word {
        Some(MatchTier::WordStart)
    } else if key.contains(query_key) {
        Some(MatchTier::InsideWord)
    } else {
        None
    }
}

fn rank(query_key: &str, candidates: Vec<ItemCandidate>) -> Vec<ItemSuggestion> {
    let mut matches: Vec<_> = candidates
        .into_iter()
        .filter_map(|candidate| Some((match_tier(query_key, &candidate.name)?, candidate)))
        .collect();
    matches.sort_by_cached_key(|(tier, candidate)| {
        (
            *tier,
            Reverse(candidate.purchases),
            Reverse(candidate.last_used_ms),
            candidate.name.chars().count(),
            candidate.name.clone(),
        )
    });
    matches
        .into_iter()
        .take(SEARCH_LIMIT)
        .map(|(_, candidate)| ItemSuggestion {
            id: candidate.id,
            name: candidate.name,
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::{MatchTier, SEARCH_LIMIT, match_tier, rank};
    use crate::entities::item::ItemCandidate;
    use uuid::Uuid;

    fn candidate(name: &str, purchases: i64, last_used_ms: i64) -> ItemCandidate {
        ItemCandidate {
            id: Uuid::new_v4(),
            name: name.to_owned(),
            purchases,
            last_used_ms,
        }
    }

    fn ranked(query: &str, candidates: Vec<ItemCandidate>) -> Vec<String> {
        rank(query, candidates)
            .into_iter()
            .map(|suggestion| suggestion.name)
            .collect()
    }

    #[test]
    fn tiers_go_from_name_start_to_word_start_to_inside_a_word() {
        assert_eq!(match_tier("milch", "Milchreis"), Some(MatchTier::NameStart));
        assert_eq!(
            match_tier("milch", "Hafer Milch"),
            Some(MatchTier::WordStart)
        );
        assert_eq!(
            match_tier("brot", "Vollkorn-Brot"),
            Some(MatchTier::WordStart)
        );
        assert_eq!(
            match_tier("milch", "Hafermilch"),
            Some(MatchTier::InsideWord)
        );
        assert_eq!(match_tier("milch", "Butter"), None);
    }

    #[test]
    fn a_later_occurrence_can_still_start_a_word() {
        assert_eq!(
            match_tier("milch", "Kokosmilch Milch"),
            Some(MatchTier::WordStart)
        );
    }

    #[test]
    fn matching_ignores_diacritics_in_both_directions() {
        assert_eq!(match_tier("apfel", "Äpfel"), Some(MatchTier::NameStart));
        assert_eq!(match_tier("apfel", "Apfelmus"), Some(MatchTier::NameStart));
        assert_eq!(match_tier("strasse", "Straße"), Some(MatchTier::NameStart));
        assert_eq!(match_tier("cig", "Çiğ köfte"), Some(MatchTier::NameStart));
        assert_eq!(match_tier("kofte", "Çiğ köfte"), Some(MatchTier::WordStart));
        assert_eq!(match_tier("sek", "Toz şeker"), Some(MatchTier::WordStart));
        assert_eq!(
            match_tier("mizi", "Kırmızı biber"),
            Some(MatchTier::InsideWord)
        );
    }

    #[test]
    fn a_better_tier_wins_over_more_purchases() {
        let names = ranked(
            "milch",
            vec![
                candidate("Hafermilch", 50, 3),
                candidate("Hafer Milch", 20, 2),
                candidate("Milch", 1, 1),
            ],
        );
        assert_eq!(names, ["Milch", "Hafer Milch", "Hafermilch"]);
    }

    #[test]
    fn within_a_tier_purchases_then_recency_then_length_then_name() {
        let names = ranked(
            "b",
            vec![
                candidate("Bananen", 1, 5),
                candidate("Butter", 3, 1),
                candidate("Brot", 1, 9),
                candidate("Bier", 1, 5),
                candidate("Birnen", 1, 5),
            ],
        );
        assert_eq!(names, ["Butter", "Brot", "Bier", "Birnen", "Bananen"]);
    }

    #[test]
    fn keeps_only_matches_and_at_most_the_limit() {
        let mut candidates: Vec<_> = (0..30)
            .map(|i| candidate(&format!("Tee {i}"), i, 0))
            .collect();
        candidates.push(candidate("Kaffee", 100, 0));
        let names = ranked("tee", candidates);
        assert_eq!(names.len(), SEARCH_LIMIT);
        assert_eq!(names.first().map(String::as_str), Some("Tee 29"));
        assert!(!names.iter().any(|name| name == "Kaffee"));
    }
}
