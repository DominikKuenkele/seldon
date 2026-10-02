use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::{
    domain::{command::OrderingRepository, error::StorageError},
    entities::ordering::ShopConsumption,
    infrastructure::postgres::consumptions::shop_consumptions,
};

#[async_trait]
impl OrderingRepository for PgCommandUnitOfWork {
    #[tracing::instrument(skip_all, name = "db.ordering.record_consumption")]
    async fn record_consumption(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        shop_id: Uuid,
        consumed_at_ms: i64,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO consumption_history \
             (id, user_id, basket_id, basket_item_id, shop_id, consumed_at) \
             VALUES ($1, $2, $3, $4, $5, to_timestamp($6::DOUBLE PRECISION / 1000))",
        )
        .bind(Uuid::new_v4())
        .bind(user_id)
        .bind(basket_id)
        .bind(basket_item_id)
        .bind(shop_id)
        .bind(consumed_at_ms)
        .execute(&mut *self.transaction)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.ordering.shop_consumptions")]
    async fn shop_consumptions(
        &mut self,
        shop_id: Uuid,
        limit: i64,
    ) -> Result<Vec<ShopConsumption>, StorageError> {
        shop_consumptions(&mut *self.transaction, shop_id, limit).await
    }
}
