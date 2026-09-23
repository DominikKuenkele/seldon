use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::domain::{command::BasketItemRepository, error::StorageError};

#[async_trait]
impl BasketItemRepository for PgCommandUnitOfWork {
    async fn reactivate(
        &mut self,
        owner_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_id: Uuid,
        display_name: &str,
    ) -> Result<bool, StorageError> {
        // The id change propagates to consumption_history via its
        // ON UPDATE CASCADE foreign key.
        let reactivated = sqlx::query(
            "UPDATE basket_items SET id = $1, removed_at = NULL, display_name = $2, \
             added_at = NOW(), updated_at = NOW() \
             WHERE basket_id = $3 AND item_id = $4 AND removed_at IS NOT NULL \
             AND EXISTS (SELECT 1 FROM baskets WHERE id = $3 AND owner_id = $5 AND deleted_at IS NULL)",
        )
        .bind(basket_item_id)
        .bind(display_name)
        .bind(basket_id)
        .bind(item_id)
        .bind(owner_id)
        .execute(&mut *self.transaction)
        .await?;
        Ok(reactivated.rows_affected() == 1)
    }

    async fn insert(
        &mut self,
        owner_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_id: Uuid,
        display_name: &str,
    ) -> Result<bool, StorageError> {
        let inserted = sqlx::query(
            "INSERT INTO basket_items (id, basket_id, item_id, display_name) \
             SELECT $1, $2, $3, $4 \
             WHERE EXISTS (SELECT 1 FROM baskets WHERE id = $2 AND owner_id = $5 AND deleted_at IS NULL) \
             ON CONFLICT DO NOTHING",
        )
        .bind(basket_item_id)
        .bind(basket_id)
        .bind(item_id)
        .bind(display_name)
        .bind(owner_id)
        .execute(&mut *self.transaction)
        .await?;
        Ok(inserted.rows_affected() == 1)
    }

    async fn remove(
        &mut self,
        owner_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<bool, StorageError> {
        let removed = sqlx::query(
            "UPDATE basket_items SET removed_at = NOW(), updated_at = NOW() \
             WHERE id = $1 AND basket_id = $2 AND removed_at IS NULL \
             AND EXISTS (SELECT 1 FROM baskets WHERE id = $2 AND owner_id = $3 AND deleted_at IS NULL)",
        )
        .bind(basket_item_id)
        .bind(basket_id)
        .bind(owner_id)
        .execute(&mut *self.transaction)
        .await?;
        Ok(removed.rows_affected() == 1)
    }

    async fn consume(
        &mut self,
        owner_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<Option<Uuid>, StorageError> {
        Ok(sqlx::query_scalar(
            "UPDATE basket_items SET removed_at = NOW(), updated_at = NOW() \
             WHERE id = $1 AND basket_id = $2 AND removed_at IS NULL \
             AND EXISTS (SELECT 1 FROM baskets WHERE id = $2 AND owner_id = $3 AND deleted_at IS NULL) \
             RETURNING item_id",
        )
        .bind(basket_item_id)
        .bind(basket_id)
        .bind(owner_id)
        .fetch_optional(&mut *self.transaction)
        .await?)
    }
}
