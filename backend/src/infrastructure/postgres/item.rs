use async_trait::async_trait;
use sqlx::PgPool;
use uuid::Uuid;

use crate::{
    domain::{error::StorageError, item::ItemRepository},
    entities::item::ItemSuggestion,
};

pub struct PgItemRepository {
    pool: PgPool,
}

impl PgItemRepository {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }
}

#[async_trait]
impl ItemRepository for PgItemRepository {
    async fn search_used_by(
        &self,
        user_id: Uuid,
        canonical_prefix: &str,
        exclude_active_in_basket: Option<Uuid>,
        limit: i64,
    ) -> Result<Vec<ItemSuggestion>, StorageError> {
        let pattern = format!("{}%", escape_like(canonical_prefix));
        let rows: Vec<(Uuid, String)> = sqlx::query_as(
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
        .bind(pattern)
        .bind(exclude_active_in_basket)
        .bind(user_id)
        .bind(limit)
        .fetch_all(&self.pool)
        .await?;
        Ok(rows
            .into_iter()
            .map(|(id, name)| ItemSuggestion { id, name })
            .collect())
    }

    async fn delete_history_unless_active(
        &self,
        user_id: Uuid,
        item_id: Uuid,
    ) -> Result<u64, StorageError> {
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
        Ok(result.rows_affected())
    }

    async fn is_active_for(&self, user_id: Uuid, item_id: Uuid) -> Result<bool, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT EXISTS ( \
                 SELECT 1 FROM basket_items bi \
                 JOIN baskets b ON b.id = bi.basket_id \
                 WHERE bi.item_id = $1 AND b.owner_id = $2 AND bi.removed_at IS NULL \
             )",
        )
        .bind(item_id)
        .bind(user_id)
        .fetch_one(&self.pool)
        .await?)
    }
}

fn escape_like(value: &str) -> String {
    value
        .replace('\\', "\\\\")
        .replace('%', "\\%")
        .replace('_', "\\_")
}
