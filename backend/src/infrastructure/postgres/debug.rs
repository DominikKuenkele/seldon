use std::collections::HashMap;

use async_trait::async_trait;
use sqlx::{PgPool, types::Json};
use uuid::Uuid;

use crate::{
    domain::{debug::OrderingInsightsRepository, error::StorageError},
    entities::ordering::{Consumption, ShopConsumption},
    infrastructure::postgres::consumptions,
};

pub struct PgOrderingInsightsRepository {
    pool: PgPool,
}

impl PgOrderingInsightsRepository {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }
}

type ConsumptionRow = (i64, Uuid, Uuid, String, Uuid, i64);

#[async_trait]
impl OrderingInsightsRepository for PgOrderingInsightsRepository {
    #[tracing::instrument(skip_all, name = "db.debug.owns_shop")]
    async fn owns_shop(&self, user_id: Uuid, shop_id: Uuid) -> Result<bool, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT EXISTS (SELECT 1 FROM shop_members WHERE shop_id = $1 AND user_id = $2)",
        )
        .bind(shop_id)
        .bind(user_id)
        .fetch_one(&self.pool)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.debug.owns_basket")]

    async fn owns_basket(&self, user_id: Uuid, basket_id: Uuid) -> Result<bool, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT EXISTS (SELECT 1 FROM basket_members WHERE basket_id = $1 AND user_id = $2)",
        )
        .bind(basket_id)
        .bind(user_id)
        .fetch_one(&self.pool)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.debug.current_order")]

    async fn current_order(&self, user_id: Uuid, shop_id: Uuid) -> Result<Vec<Uuid>, StorageError> {
        let order: Option<Json<Option<Vec<Uuid>>>> = sqlx::query_scalar(
            "SELECT snapshot -> 'ordered_canonical_item_ids' FROM sync_changes \
             WHERE user_id = $1 AND entity_type = 'shop' AND entity_id = $2 \
             AND operation = 'upsert' \
             ORDER BY cursor DESC LIMIT 1",
        )
        .bind(user_id)
        .bind(shop_id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(order.and_then(|Json(order)| order).unwrap_or_default())
    }

    #[tracing::instrument(skip_all, name = "db.debug.shop_consumptions")]

    async fn shop_consumptions(
        &self,
        shop_id: Uuid,
        limit: i64,
    ) -> Result<Vec<ShopConsumption>, StorageError> {
        consumptions::shop_consumptions(&self.pool, shop_id, limit).await
    }

    #[tracing::instrument(skip_all, name = "db.debug.display_names")]

    async fn display_names(
        &self,
        user_id: Uuid,
        item_ids: &[Uuid],
    ) -> Result<HashMap<Uuid, String>, StorageError> {
        let rows: Vec<(Uuid, String)> = sqlx::query_as(
            "SELECT DISTINCT ON (bi.item_id) bi.item_id, bi.display_name \
             FROM basket_items bi \
             JOIN basket_members m ON m.basket_id = bi.basket_id AND m.user_id = $1 \
             WHERE bi.item_id = ANY($2) \
             ORDER BY bi.item_id, bi.added_at DESC",
        )
        .bind(user_id)
        .bind(item_ids)
        .fetch_all(&self.pool)
        .await?;
        Ok(rows.into_iter().collect())
    }

    #[tracing::instrument(skip_all, name = "db.debug.consumptions")]

    async fn consumptions(
        &self,
        user_id: Uuid,
        basket_id: Uuid,
        limit: i64,
    ) -> Result<Vec<Consumption>, StorageError> {
        let rows: Vec<ConsumptionRow> = sqlx::query_as(
            "SELECT ch.sequence, ch.basket_item_id, bi.item_id, bi.display_name, ch.shop_id, \
             (EXTRACT(EPOCH FROM ch.consumed_at) * 1000)::BIGINT AS consumed_at_ms \
             FROM consumption_history ch \
             JOIN basket_items bi ON bi.id = ch.basket_item_id \
             WHERE ch.basket_id = $1 \
             AND EXISTS (SELECT 1 FROM basket_members m WHERE m.basket_id = $1 AND m.user_id = $2) \
             ORDER BY ch.sequence DESC \
             LIMIT $3",
        )
        .bind(basket_id)
        .bind(user_id)
        .bind(limit)
        .fetch_all(&self.pool)
        .await?;
        Ok(rows
            .into_iter()
            .map(
                |(sequence, basket_item_id, item_id, display_name, shop_id, consumed_at_ms)| {
                    Consumption {
                        sequence,
                        basket_item_id,
                        item_id,
                        display_name,
                        shop_id,
                        consumed_at_ms,
                    }
                },
            )
            .collect())
    }
}
