use std::sync::Arc;

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::error::StorageError, entities::item::DeleteOutcome, entities::item::ItemSuggestion,
    libs::text::canonical_name,
};

const SEARCH_LIMIT: i64 = 20;

#[async_trait]
pub trait ItemRepository: Send + Sync {
    async fn search_used_by(
        &self,
        user_id: Uuid,
        canonical_prefix: &str,
        exclude_active_in_basket: Option<Uuid>,
        limit: i64,
    ) -> Result<Vec<ItemSuggestion>, StorageError>;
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
        let normalized = canonical_name(query);
        if normalized.is_empty() {
            return Ok(vec![]);
        }
        let suggestions = self
            .repository
            .search_used_by(user_id, &normalized, basket_id, SEARCH_LIMIT)
            .await?;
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
