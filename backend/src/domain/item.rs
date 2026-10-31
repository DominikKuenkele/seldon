use std::{
    cmp::Reverse,
    collections::{BTreeSet, HashMap},
    sync::Arc,
};

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::error::StorageError,
    entities::item::{
        BasketStats, DeleteOutcome, ItemCandidate, ItemStats, ItemSuggestion, Purchase,
        RecommendationSettings,
    },
    libs::text::search_key,
};

const SEARCH_LIMIT: usize = 20;
const CANDIDATE_LIMIT: i64 = 2_000;
const PURCHASE_LIMIT: i64 = 5_000;
const DAY_MS: i64 = 86_400_000;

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
    /// The basket's latest purchases, newest first; none unless the user is a member.
    async fn basket_purchases(
        &self,
        user_id: Uuid,
        basket_id: Uuid,
        limit: i64,
    ) -> Result<Vec<Purchase>, StorageError>;
}

pub struct Handler {
    repository: Arc<dyn ItemRepository>,
    recommendations: RecommendationSettings,
}

impl Handler {
    pub fn new(
        repository: Arc<dyn ItemRepository>,
        recommendations: RecommendationSettings,
    ) -> Self {
        Self {
            repository,
            recommendations,
        }
    }

    #[tracing::instrument(skip_all, fields(%user_id, %basket_id, items = tracing::field::Empty))]
    pub async fn basket_stats(
        &self,
        user_id: Uuid,
        basket_id: Uuid,
    ) -> Result<BasketStats, StorageError> {
        let purchases = self
            .repository
            .basket_purchases(user_id, basket_id, PURCHASE_LIMIT)
            .await?;
        let items = item_stats(purchases, &self.recommendations);
        tracing::Span::current().record("items", items.len());
        Ok(BasketStats {
            settings: self.recommendations,
            items,
        })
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

/// Purchases count once per day, so a repeat within a trip doesn't shorten the interval;
/// the median gap ignores a single long break.
fn item_stats(purchases: Vec<Purchase>, settings: &RecommendationSettings) -> Vec<ItemStats> {
    struct Seen {
        name: String,
        days: BTreeSet<i64>,
        last_ms: i64,
        shops: BTreeSet<Uuid>,
    }
    let mut by_item: HashMap<Uuid, Seen> = HashMap::new();
    for purchase in purchases {
        let seen = by_item.entry(purchase.item_id).or_insert_with(|| Seen {
            name: purchase.name.clone(),
            days: BTreeSet::new(),
            last_ms: purchase.consumed_at_ms,
            shops: BTreeSet::new(),
        });
        seen.days.insert(purchase.consumed_at_ms.div_euclid(DAY_MS));
        seen.last_ms = seen.last_ms.max(purchase.consumed_at_ms);
        seen.shops.insert(purchase.shop_id);
    }
    let mut stats: Vec<_> = by_item
        .into_iter()
        .filter(|(_, seen)| seen.days.len() >= settings.min_purchase_days)
        .map(|(item_id, seen)| ItemStats {
            item_id,
            purchase_days: seen.days.len(),
            interval_days: median_gap(&seen.days),
            last_purchase_ms: seen.last_ms,
            shop_ids: seen.shops.into_iter().collect(),
            name: seen.name,
        })
        .collect();
    stats.sort_by_key(|item| {
        (
            Reverse(item.purchase_days),
            Reverse(item.last_purchase_ms),
            item.item_id,
        )
    });
    capped_per_shop(stats, settings.max_items)
}

/// Per shop, so a basket's main shop can't crowd out a smaller one's items.
fn capped_per_shop(stats: Vec<ItemStats>, max_items: usize) -> Vec<ItemStats> {
    let mut per_shop: HashMap<Uuid, usize> = HashMap::new();
    stats
        .into_iter()
        .filter(|item| {
            let mut keep = false;
            for shop in &item.shop_ids {
                let count = per_shop.entry(*shop).or_default();
                if *count < max_items {
                    *count += 1;
                    keep = true;
                }
            }
            keep
        })
        .collect()
}

#[allow(clippy::cast_precision_loss)]
fn median_gap(days: &BTreeSet<i64>) -> f64 {
    let ordered: Vec<_> = days.iter().copied().collect();
    let mut gaps: Vec<_> = ordered.windows(2).map(|pair| pair[1] - pair[0]).collect();
    gaps.sort_unstable();
    let middle = gaps.len() / 2;
    if gaps.len() % 2 == 0 {
        (gaps[middle - 1] + gaps[middle]) as f64 / 2.0
    } else {
        gaps[middle] as f64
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
    use super::{DAY_MS, MatchTier, SEARCH_LIMIT, item_stats, match_tier, rank};
    use crate::entities::item::{ItemCandidate, Purchase, RecommendationSettings};
    use uuid::Uuid;

    const SETTINGS: RecommendationSettings = RecommendationSettings {
        min_purchase_days: 3,
        max_items: 2,
        due_fraction: 0.9,
        max_overdue_factor: 3.0,
        recent_days: 2,
        max_shown: 5,
    };

    fn bought(item_id: Uuid, shop_id: Uuid, day: i64) -> Purchase {
        Purchase {
            item_id,
            name: format!("item {day}"),
            shop_id,
            consumed_at_ms: day * DAY_MS + 10 * 3_600_000,
        }
    }

    #[test]
    fn the_interval_is_the_median_gap_between_purchase_days() {
        let (milk, shop) = (Uuid::new_v4(), Uuid::new_v4());
        let purchases = [30, 23, 16, 1].map(|day| bought(milk, shop, day)).to_vec();

        let stats = item_stats(purchases, &SETTINGS);

        assert_eq!(stats.len(), 1);
        assert!((stats[0].interval_days - 7.0).abs() < f64::EPSILON);
        assert_eq!(stats[0].purchase_days, 4);
        assert_eq!(stats[0].last_purchase_ms, 30 * DAY_MS + 10 * 3_600_000);
        assert_eq!(stats[0].name, "item 30", "the newest purchase names it");
    }

    #[test]
    fn several_purchases_on_one_day_count_once() {
        let (milk, shop) = (Uuid::new_v4(), Uuid::new_v4());
        let purchases = [20, 20, 20, 13, 6]
            .map(|day| bought(milk, shop, day))
            .to_vec();

        let stats = item_stats(purchases, &SETTINGS);

        assert_eq!(stats[0].purchase_days, 3);
        assert!((stats[0].interval_days - 7.0).abs() < f64::EPSILON);
    }

    #[test]
    fn too_little_history_is_left_out() {
        let (milk, shop) = (Uuid::new_v4(), Uuid::new_v4());
        let purchases = [8, 1].map(|day| bought(milk, shop, day)).to_vec();

        assert!(item_stats(purchases, &SETTINGS).is_empty());
    }

    #[test]
    fn a_smaller_shop_keeps_its_own_items() {
        let (supermarket, drugstore) = (Uuid::new_v4(), Uuid::new_v4());
        let mut purchases = vec![];
        for _ in 0..3 {
            let item = Uuid::new_v4();
            purchases.extend([1, 2, 3, 4, 5].map(|day| bought(item, supermarket, day)));
        }
        let soap = Uuid::new_v4();
        purchases.extend([1, 8, 15].map(|day| bought(soap, drugstore, day)));

        let stats = item_stats(purchases, &SETTINGS);

        assert!(stats.iter().any(|item| item.item_id == soap));
        assert_eq!(
            stats.len(),
            3,
            "two per shop: the supermarket's best two and the soap"
        );
    }

    #[test]
    fn keeps_the_most_bought_items_and_their_shops() {
        let (shop_a, shop_b) = (Uuid::new_v4(), Uuid::new_v4());
        let (often, sometimes, rarely) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
        let mut purchases = vec![
            bought(often, shop_a, 1),
            bought(often, shop_b, 2),
            bought(often, shop_a, 3),
            bought(often, shop_a, 4),
        ];
        purchases.extend([1, 5, 9, 13].map(|day| bought(sometimes, shop_a, day)));
        purchases.extend([1, 5, 9].map(|day| bought(rarely, shop_a, day)));

        let stats = item_stats(purchases, &SETTINGS);

        let ids: Vec<_> = stats.iter().map(|item| item.item_id).collect();
        assert_eq!(ids, [sometimes, often], "equal days: the more recent first");
        assert!(!ids.contains(&rarely));
        let mut shops = vec![shop_a, shop_b];
        shops.sort();
        assert_eq!(stats[1].shop_ids, shops);
    }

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
