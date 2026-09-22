use serde::Serialize;
use sqlx::PgPool;
use uuid::Uuid;

use crate::libs::text::canonical_name;

const SEARCH_LIMIT: i64 = 20;

#[derive(Debug, Serialize)]
pub struct ItemSuggestion {
    pub id: Uuid,
    pub name: String,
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
    pool: PgPool,
}

impl Handler {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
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
    ) -> Result<Vec<ItemSuggestion>, sqlx::Error> {
        let normalized = canonical_name(query);
        if normalized.is_empty() {
            return Ok(vec![]);
        }
        let prefix = format!("{}%", escape_like(&normalized));

        sqlx::query_as(
            "SELECT i.id, i.display_name AS name FROM items i \
             WHERE i.canonical_name LIKE $1 ESCAPE '\\' \
             AND EXISTS ( \
                 SELECT 1 FROM basket_items bi \
                 JOIN baskets b ON b.id = bi.basket_id \
                 WHERE bi.item_id = i.id AND b.owner_id = $3 \
             ) \
             AND NOT EXISTS ( \
                 SELECT 1 FROM basket_items bi \
                 JOIN baskets b ON b.id = bi.basket_id \
                 WHERE bi.item_id = i.id AND bi.basket_id = $2 \
                 AND bi.removed_at IS NULL AND b.owner_id = $3 \
             ) \
             ORDER BY i.display_name \
             LIMIT $4",
        )
        .bind(prefix)
        .bind(basket_id)
        .bind(user_id)
        .bind(SEARCH_LIMIT)
        .fetch_all(&self.pool)
        .await
        .map(|rows: Vec<(Uuid, String)>| {
            rows.into_iter()
                .map(|(id, name)| ItemSuggestion { id, name })
                .collect()
        })
    }

    /// Removes an item from the requesting user's own view only: deletes
    /// their own historical (already removed/consumed) `basket_items` rows
    /// for it, which cascades away their own `consumption_history` for that
    /// item too (accepted — its learned ordering starts over if re-added).
    /// Never touches the global `items` row or any other user's data.
    /// Refuses if the item is still active on one of the user's own lists.
    pub async fn delete(&self, user_id: Uuid, item_id: Uuid) -> Result<DeleteOutcome, sqlx::Error> {
        let result = sqlx::query(
            "DELETE FROM basket_items \
             WHERE item_id = $1 \
             AND removed_at IS NOT NULL \
             AND basket_id IN (SELECT id FROM baskets WHERE owner_id = $2) \
             AND NOT EXISTS ( \
                 SELECT 1 FROM basket_items bi \
                 JOIN baskets b ON b.id = bi.basket_id \
                 WHERE bi.item_id = $1 AND b.owner_id = $2 AND bi.removed_at IS NULL \
             )",
        )
        .bind(item_id)
        .bind(user_id)
        .execute(&self.pool)
        .await?;

        if result.rows_affected() > 0 {
            return Ok(DeleteOutcome::Deleted);
        }

        let in_use: bool = sqlx::query_scalar(
            "SELECT EXISTS ( \
                 SELECT 1 FROM basket_items bi \
                 JOIN baskets b ON b.id = bi.basket_id \
                 WHERE bi.item_id = $1 AND b.owner_id = $2 AND bi.removed_at IS NULL \
             )",
        )
        .bind(item_id)
        .bind(user_id)
        .fetch_one(&self.pool)
        .await?;

        Ok(if in_use {
            DeleteOutcome::InUse
        } else {
            DeleteOutcome::NotFound
        })
    }
}

fn escape_like(value: &str) -> String {
    value.replace('\\', "\\\\").replace('%', "\\%").replace('_', "\\_")
}
