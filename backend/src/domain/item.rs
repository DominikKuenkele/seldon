use std::sync::Arc;

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::error::StorageError, entities::item::ItemSuggestion, libs::text::canonical_name,
};

const SEARCH_LIMIT: i64 = 20;

#[async_trait]
pub trait ItemRepository: Send + Sync {
    /// Items whose canonical name starts with `canonical_prefix` that `user_id`
    /// has a `basket_items` row for (active or historical) in a basket they
    /// own, excluding items currently active in `exclude_active_in_basket`.
    async fn search_used_by(
        &self,
        user_id: Uuid,
        canonical_prefix: &str,
        exclude_active_in_basket: Option<Uuid>,
        limit: i64,
    ) -> Result<Vec<ItemSuggestion>, StorageError>;
    /// Hard-deletes the user's own historical (removed/consumed) rows for
    /// the item, unless it is still active on one of their lists. Returns
    /// the number of rows deleted.
    async fn delete_history_unless_active(
        &self,
        user_id: Uuid,
        item_id: Uuid,
    ) -> Result<u64, StorageError>;
    /// Whether the item is active on one of the user's own lists.
    async fn is_active_for(&self, user_id: Uuid, item_id: Uuid) -> Result<bool, StorageError>;
}

#[derive(Debug, PartialEq, Eq)]
pub enum DeleteOutcome {
    Deleted,
    /// The requesting user has no basket_items row (active or historical)
    /// for this item at all.
    NotFound,
    /// Still active on one of the requesting user's own lists right now.
    InUse,
}

pub struct Handler {
    repository: Arc<dyn ItemRepository>,
}

impl Handler {
    pub fn new(repository: Arc<dyn ItemRepository>) -> Self {
        Self { repository }
    }

    /// Suggests items the requesting user has used before (on any basket
    /// they own, active or historical) whose name starts with `query`, so
    /// users pick an already-used spelling instead of minting a
    /// near-duplicate item. Scoped to the user's own usage so one user's
    /// item names are never revealed to another — a brand-new item nobody
    /// (from this user's view) has used simply won't be suggested; typing it
    /// fresh still dedupes silently server-side against the global catalog
    /// if it happens to match another user's item. Items already active in
    /// `basket_id` (when given and owned by `user_id`) are excluded, since
    /// re-adding them is redundant.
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
        self.repository
            .search_used_by(user_id, &normalized, basket_id, SEARCH_LIMIT)
            .await
    }

    /// Removes an item from the requesting user's own view only: deletes
    /// their own historical (already removed/consumed) `basket_items` rows
    /// for it, which cascades away their own `consumption_history` for that
    /// item too (accepted — its learned ordering starts over if re-added).
    /// Never touches the global `items` row or any other user's data.
    /// Refuses if the item is still active on one of the user's own lists.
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
