use std::sync::Arc;

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::error::StorageError, entities::item::ItemSuggestion, libs::text::canonical_name,
};

const SEARCH_LIMIT: i64 = 20;

#[async_trait]
pub trait ItemRepository: Send + Sync {
    /// Items whose canonical name starts with `canonical_prefix` that are in
    /// a basket `user_id` is a member of (active or historical). Excludes
    /// items currently active in `exclude_active_in_basket`. Names are that
    /// spelling, never the global catalog's.
    async fn search_used_by(
        &self,
        user_id: Uuid,
        canonical_prefix: &str,
        exclude_active_in_basket: Option<Uuid>,
        limit: i64,
    ) -> Result<Vec<ItemSuggestion>, StorageError>;
    /// Hard-deletes the historical (removed/consumed) rows for the item in
    /// baskets the user is a member of, unless it is still active in one of
    /// them. Returns the number of rows deleted.
    async fn delete_history_unless_active(
        &self,
        user_id: Uuid,
        item_id: Uuid,
    ) -> Result<u64, StorageError>;
    /// Whether the item is active in a basket the user is a member of.
    async fn is_active_for(&self, user_id: Uuid, item_id: Uuid) -> Result<bool, StorageError>;
}

#[derive(Debug, PartialEq, Eq)]
pub enum DeleteOutcome {
    Deleted,
    /// The requesting user has no basket_items row (active or historical)
    /// for this item at all.
    NotFound,
    /// Still active in a basket the requesting user is a member of.
    InUse,
}

pub struct Handler {
    repository: Arc<dyn ItemRepository>,
}

impl Handler {
    pub fn new(repository: Arc<dyn ItemRepository>) -> Self {
        Self { repository }
    }

    /// Suggests items whose name starts with `query` from the baskets the
    /// requesting user is a member of (active or historical items, so
    /// everything ever bought from them too). That steers users onto an
    /// existing spelling instead of minting a near-duplicate. Items only used
    /// in baskets the user can't access are never revealed, even when they
    /// were bought at a shop the user shares; typing one fresh still dedupes
    /// silently server-side against the global catalog. Items already active
    /// in `basket_id` are excluded, since re-adding them is redundant.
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

    /// Deletes the item's historical (already removed/consumed) `basket_items`
    /// rows in every basket the requesting user is a member of, which
    /// cascades away that `consumption_history` too (accepted — its learned
    /// ordering starts over if re-added). In a shared basket that affects all
    /// members, consistent with members having full rights. Never touches
    /// the global `items` row or baskets the user can't access. Refuses if
    /// the item is still active in one of those baskets.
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
