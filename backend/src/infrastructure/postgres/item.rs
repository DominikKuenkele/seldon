use async_trait::async_trait;
use sqlx::PgPool;
use uuid::Uuid;

use crate::{
    domain::{error::StorageError, item::ItemRepository},
    entities::item::{ItemCandidate, Purchase},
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
    #[tracing::instrument(skip_all, name = "db.items.candidates_used_by")]
    async fn candidates_used_by(
        &self,
        user_id: Uuid,
        exclude_active_in_basket: Option<Uuid>,
        limit: i64,
    ) -> Result<Vec<ItemCandidate>, StorageError> {
        let rows: Vec<(Uuid, String, i64, i64)> = sqlx::query_as(
            "WITH used AS ( \
                 SELECT bi.id, bi.item_id, bi.display_name, bi.added_at \
                 FROM basket_items bi \
                 JOIN baskets b ON b.id = bi.basket_id AND b.deleted_at IS NULL \
                 JOIN basket_members m ON m.basket_id = bi.basket_id AND m.user_id = $1 \
             ), \
             stats AS ( \
                 SELECT u.item_id, \
                     (ARRAY_AGG(u.display_name ORDER BY u.added_at DESC))[1] AS display_name, \
                     COUNT(ch.id) AS purchases, \
                     GREATEST(MAX(u.added_at), MAX(ch.consumed_at)) AS last_used \
                 FROM used u \
                 LEFT JOIN consumption_history ch ON ch.basket_item_id = u.id \
                 GROUP BY u.item_id \
             ) \
             SELECT s.item_id, s.display_name, s.purchases, \
                 (EXTRACT(EPOCH FROM s.last_used) * 1000)::BIGINT \
             FROM stats s \
             WHERE NOT EXISTS ( \
                 SELECT 1 FROM basket_items bi \
                 JOIN basket_members m ON m.basket_id = bi.basket_id AND m.user_id = $1 \
                 WHERE bi.item_id = s.item_id AND bi.basket_id = $2 \
                 AND bi.removed_at IS NULL \
             ) \
             ORDER BY s.last_used DESC, s.item_id \
             LIMIT $3",
        )
        .bind(user_id)
        .bind(exclude_active_in_basket)
        .bind(limit)
        .fetch_all(&self.pool)
        .await?;
        Ok(rows
            .into_iter()
            .map(|(id, name, purchases, last_used_ms)| ItemCandidate {
                id,
                name,
                purchases,
                last_used_ms,
            })
            .collect())
    }

    #[tracing::instrument(skip_all, name = "db.items.basket_purchases")]
    async fn basket_purchases(
        &self,
        user_id: Uuid,
        basket_id: Uuid,
        limit: i64,
    ) -> Result<Vec<Purchase>, StorageError> {
        let rows: Vec<(Uuid, String, Uuid, i64)> = sqlx::query_as(
            "SELECT bi.item_id, bi.display_name, ch.shop_id, \
                 (EXTRACT(EPOCH FROM ch.consumed_at) * 1000)::BIGINT \
             FROM consumption_history ch \
             JOIN baskets b ON b.id = ch.basket_id AND b.deleted_at IS NULL \
             JOIN basket_members m ON m.basket_id = ch.basket_id AND m.user_id = $1 \
             JOIN basket_items bi ON bi.id = ch.basket_item_id \
             WHERE ch.basket_id = $2 \
             ORDER BY ch.sequence DESC \
             LIMIT $3",
        )
        .bind(user_id)
        .bind(basket_id)
        .bind(limit)
        .fetch_all(&self.pool)
        .await?;
        Ok(rows
            .into_iter()
            .map(|(item_id, name, shop_id, consumed_at_ms)| Purchase {
                item_id,
                name,
                shop_id,
                consumed_at_ms,
            })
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
