use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::{
    domain::{command::OrderingRepository, error::StorageError},
    entities::ordering::{LastConsumption, TransitionEdge},
};

#[async_trait]
impl OrderingRepository for PgCommandUnitOfWork {
    async fn last_consumption(
        &mut self,
        basket_id: Uuid,
        shop_id: Uuid,
        user_id: Uuid,
    ) -> Result<Option<LastConsumption>, StorageError> {
        // `sequence`, not `consumed_at`: timestamps can tie.
        let row: Option<(Uuid, i64)> = sqlx::query_as(
            "SELECT bi.item_id, (EXTRACT(EPOCH FROM ch.consumed_at) * 1000)::BIGINT \
             FROM consumption_history ch \
             JOIN basket_items bi ON bi.id = ch.basket_item_id \
             WHERE ch.basket_id = $1 AND ch.shop_id = $2 AND ch.user_id = $3 \
             ORDER BY ch.sequence DESC LIMIT 1",
        )
        .bind(basket_id)
        .bind(shop_id)
        .bind(user_id)
        .fetch_optional(&mut *self.transaction)
        .await?;
        Ok(row.map(|(item_id, consumed_at_ms)| LastConsumption {
            item_id,
            consumed_at_ms,
        }))
    }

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

    async fn increment_transition(
        &mut self,
        shop_id: Uuid,
        from_item_id: Uuid,
        to_item_id: Uuid,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO shop_item_transitions (shop_id, from_item_id, to_item_id, weight) \
             VALUES ($1, $2, $3, 1) \
             ON CONFLICT (shop_id, from_item_id, to_item_id) \
             DO UPDATE SET weight = shop_item_transitions.weight + 1",
        )
        .bind(shop_id)
        .bind(from_item_id)
        .bind(to_item_id)
        .execute(&mut *self.transaction)
        .await?;
        Ok(())
    }

    async fn transitions(&mut self, shop_id: Uuid) -> Result<Vec<TransitionEdge>, StorageError> {
        let rows: Vec<(Uuid, Uuid, i32)> = sqlx::query_as(
            "SELECT from_item_id, to_item_id, weight FROM shop_item_transitions WHERE shop_id = $1",
        )
        .bind(shop_id)
        .fetch_all(&mut *self.transaction)
        .await?;
        Ok(rows
            .into_iter()
            .map(|(from_item_id, to_item_id, weight)| TransitionEdge {
                from_item_id,
                to_item_id,
                weight,
            })
            .collect())
    }
}
