use serde::Serialize;
use sqlx::{PgPool, error::ErrorKind};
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
    NotFound,
    /// Still on someone's list right now (an active `basket_items` row
    /// references it).
    InUse,
    /// Nothing has it on a list anymore, but a removed/consumed
    /// `basket_items` row (and its `consumption_history`) still references
    /// it, so deleting it would orphan that history.
    HasHistory,
}

pub struct Handler {
    pool: PgPool,
}

impl Handler {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }

    /// Suggests existing catalog items whose name starts with `query`, so
    /// users pick an already-used spelling instead of minting a near-duplicate
    /// item. Items already active in `basket_id` (when given and owned by
    /// `user_id`) are excluded, since re-adding them is redundant.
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

    /// Deletes an item from the global catalog. Refuses (rather than
    /// cascading) if anything still references it: an active basket_items
    /// row means it's genuinely still in use; a removed one means deleting
    /// it would orphan consumption_history/graph data for that item.
    pub async fn delete(&self, item_id: Uuid) -> Result<DeleteOutcome, sqlx::Error> {
        let result = sqlx::query(
            "DELETE FROM items WHERE id = $1 \
             AND NOT EXISTS ( \
                 SELECT 1 FROM basket_items WHERE item_id = $1 AND removed_at IS NULL \
             )",
        )
        .bind(item_id)
        .execute(&self.pool)
        .await;

        match result {
            Ok(result) if result.rows_affected() == 1 => Ok(DeleteOutcome::Deleted),
            Ok(_) => {
                let in_use: bool = sqlx::query_scalar(
                    "SELECT EXISTS ( \
                         SELECT 1 FROM basket_items WHERE item_id = $1 AND removed_at IS NULL \
                     )",
                )
                .bind(item_id)
                .fetch_one(&self.pool)
                .await?;
                Ok(if in_use {
                    DeleteOutcome::InUse
                } else {
                    DeleteOutcome::NotFound
                })
            }
            Err(sqlx::Error::Database(error)) if error.kind() == ErrorKind::ForeignKeyViolation => {
                Ok(DeleteOutcome::HasHistory)
            }
            Err(error) => Err(error),
        }
    }
}

fn escape_like(value: &str) -> String {
    value.replace('\\', "\\\\").replace('%', "\\%").replace('_', "\\_")
}
