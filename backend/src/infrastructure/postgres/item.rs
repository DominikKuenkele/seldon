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
    #[tracing::instrument(skip_all, name = "db.items.search_used_by")]
    async fn search_used_by(
        &self,
        user_id: Uuid,
        canonical_prefix: &str,
        exclude_active_in_basket: Option<Uuid>,
        limit: i64,
    ) -> Result<Vec<ItemSuggestion>, StorageError> {
        let pattern = format!("{}%", escape_like(canonical_prefix));
        let rows: Vec<(Uuid, String)> = sqlx::query_as(
            "WITH latest AS ( \
                 SELECT DISTINCT ON (bi.item_id) bi.item_id, bi.display_name \
                 FROM basket_items bi \
                 JOIN baskets b ON b.id = bi.basket_id AND b.deleted_at IS NULL \
                 JOIN basket_members m ON m.basket_id = bi.basket_id AND m.user_id = $3 \
                 JOIN items i ON i.id = bi.item_id \
                 WHERE i.canonical_name LIKE $1 ESCAPE '\\' \
                 ORDER BY bi.item_id, bi.added_at DESC \
             ) \
             SELECT l.item_id, l.display_name FROM latest l \
             WHERE NOT EXISTS ( \
                 SELECT 1 FROM basket_items bi \
                 JOIN basket_members m ON m.basket_id = bi.basket_id AND m.user_id = $3 \
                 WHERE bi.item_id = l.item_id AND bi.basket_id = $2 \
                 AND bi.removed_at IS NULL \
             ) \
             ORDER BY l.display_name \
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

    #[tracing::instrument(skip_all, name = "db.items.delete_history_unless_active")]

    async fn delete_history_unless_active(
        &self,
        user_id: Uuid,
        item_id: Uuid,
    ) -> Result<u64, StorageError> {
        let result = sqlx::query(
            "DELETE FROM basket_items \
             WHERE item_id = $1 \
             AND removed_at IS NOT NULL \
             AND basket_id IN ( \
                 SELECT m.basket_id FROM basket_members m \
                 JOIN baskets b ON b.id = m.basket_id AND b.deleted_at IS NULL \
                 WHERE m.user_id = $2 \
             ) \
             AND NOT EXISTS ( \
                 SELECT 1 FROM basket_items bi \
                 JOIN baskets b ON b.id = bi.basket_id AND b.deleted_at IS NULL \
                 JOIN basket_members m ON m.basket_id = bi.basket_id \
                 WHERE bi.item_id = $1 AND m.user_id = $2 AND bi.removed_at IS NULL \
             )",
        )
        .bind(item_id)
        .bind(user_id)
        .execute(&self.pool)
        .await?;
        Ok(result.rows_affected())
    }

    #[tracing::instrument(skip_all, name = "db.items.is_active_for")]

    async fn is_active_for(&self, user_id: Uuid, item_id: Uuid) -> Result<bool, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT EXISTS ( \
                 SELECT 1 FROM basket_items bi \
                 JOIN baskets b ON b.id = bi.basket_id AND b.deleted_at IS NULL \
                 JOIN basket_members m ON m.basket_id = bi.basket_id \
                 WHERE bi.item_id = $1 AND m.user_id = $2 AND bi.removed_at IS NULL \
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
