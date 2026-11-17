use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::{
    domain::{command::BasketItemRepository, error::StorageError},
    entities::basket::BasketItemSnapshot,
};

type ItemRow = (Uuid, Uuid, String, String);

fn to_snapshot((id, canonical_item_id, name, amount): ItemRow) -> BasketItemSnapshot {
    BasketItemSnapshot {
        id,
        canonical_item_id,
        name,
        amount,
    }
}

#[async_trait]
impl BasketItemRepository for PgCommandUnitOfWork {
    #[tracing::instrument(skip_all, name = "db.basket_items.id_taken")]
    async fn id_taken(&mut self, basket_item_id: Uuid) -> Result<bool, StorageError> {
        Ok(
            sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM basket_items WHERE id = $1)")
                .bind(basket_item_id)
                .fetch_one(&mut *self.transaction)
                .await?,
        )
    }

    #[tracing::instrument(skip_all, name = "db.basket_items.active")]
    async fn active(
        &mut self,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<Option<BasketItemSnapshot>, StorageError> {
        let row: Option<ItemRow> = sqlx::query_as(
            "SELECT id, item_id, display_name, amount FROM basket_items \
             WHERE id = $1 AND basket_id = $2 AND removed_at IS NULL",
        )
        .bind(basket_item_id)
        .bind(basket_id)
        .fetch_optional(&mut *self.transaction)
        .await?;
        Ok(row.map(to_snapshot))
    }

    #[tracing::instrument(skip_all, name = "db.basket_items.active_for_item")]
    async fn active_for_item(
        &mut self,
        basket_id: Uuid,
        item_id: Uuid,
    ) -> Result<Option<BasketItemSnapshot>, StorageError> {
        let row: Option<ItemRow> = sqlx::query_as(
            "SELECT id, item_id, display_name, amount FROM basket_items \
             WHERE basket_id = $1 AND item_id = $2 AND removed_at IS NULL",
        )
        .bind(basket_id)
        .bind(item_id)
        .fetch_optional(&mut *self.transaction)
        .await?;
        Ok(row.map(to_snapshot))
    }

    #[tracing::instrument(skip_all, name = "db.basket_items.reactivate")]
    async fn reactivate(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_id: Uuid,
        display_name: &str,
        amount: &str,
    ) -> Result<bool, StorageError> {
        // The id change reaches consumption_history via its ON UPDATE CASCADE key.
        let reactivated = sqlx::query(
            "UPDATE basket_items SET id = $1, removed_at = NULL, display_name = $2, amount = $6, \
             added_at = NOW(), updated_at = NOW() \
             WHERE basket_id = $3 AND item_id = $4 AND removed_at IS NOT NULL \
             AND EXISTS (SELECT 1 FROM baskets b JOIN basket_members m ON m.basket_id = b.id \
                     WHERE b.id = $3 AND m.user_id = $5 AND b.deleted_at IS NULL)",
        )
        .bind(basket_item_id)
        .bind(display_name)
        .bind(basket_id)
        .bind(item_id)
        .bind(user_id)
        .bind(amount)
        .execute(&mut *self.transaction)
        .await?;
        Ok(reactivated.rows_affected() == 1)
    }

    #[tracing::instrument(skip_all, name = "db.basket_items.insert")]
    async fn insert(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_id: Uuid,
        display_name: &str,
        amount: &str,
    ) -> Result<bool, StorageError> {
        let inserted = sqlx::query(
            "INSERT INTO basket_items (id, basket_id, item_id, display_name, amount) \
             SELECT $1, $2, $3, $4, $6 \
             WHERE EXISTS (SELECT 1 FROM baskets b JOIN basket_members m ON m.basket_id = b.id \
                     WHERE b.id = $2 AND m.user_id = $5 AND b.deleted_at IS NULL) \
             ON CONFLICT DO NOTHING",
        )
        .bind(basket_item_id)
        .bind(basket_id)
        .bind(item_id)
        .bind(display_name)
        .bind(user_id)
        .bind(amount)
        .execute(&mut *self.transaction)
        .await?;
        Ok(inserted.rows_affected() == 1)
    }

    #[tracing::instrument(skip_all, name = "db.basket_items.set_amount")]
    async fn set_amount(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        amount: &str,
    ) -> Result<bool, StorageError> {
        let updated = sqlx::query(
            "UPDATE basket_items SET amount = $4, updated_at = NOW() \
             WHERE id = $1 AND basket_id = $2 AND removed_at IS NULL \
             AND EXISTS (SELECT 1 FROM baskets b JOIN basket_members m ON m.basket_id = b.id \
                     WHERE b.id = $2 AND m.user_id = $3 AND b.deleted_at IS NULL)",
        )
        .bind(basket_item_id)
        .bind(basket_id)
        .bind(user_id)
        .bind(amount)
        .execute(&mut *self.transaction)
        .await?;
        Ok(updated.rows_affected() == 1)
    }

    #[tracing::instrument(skip_all, name = "db.basket_items.remove")]
    async fn remove(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<bool, StorageError> {
        let removed = sqlx::query(
            "UPDATE basket_items SET removed_at = NOW(), updated_at = NOW() \
             WHERE id = $1 AND basket_id = $2 AND removed_at IS NULL \
             AND EXISTS (SELECT 1 FROM baskets b JOIN basket_members m ON m.basket_id = b.id \
                     WHERE b.id = $2 AND m.user_id = $3 AND b.deleted_at IS NULL)",
        )
        .bind(basket_item_id)
        .bind(basket_id)
        .bind(user_id)
        .execute(&mut *self.transaction)
        .await?;
        Ok(removed.rows_affected() == 1)
    }

    #[tracing::instrument(skip_all, name = "db.basket_items.consume")]
    async fn consume(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<Option<Uuid>, StorageError> {
        Ok(sqlx::query_scalar(
            "UPDATE basket_items SET removed_at = NOW(), updated_at = NOW() \
             WHERE id = $1 AND basket_id = $2 AND removed_at IS NULL \
             AND EXISTS (SELECT 1 FROM baskets b JOIN basket_members m ON m.basket_id = b.id \
                     WHERE b.id = $2 AND m.user_id = $3 AND b.deleted_at IS NULL) \
             RETURNING item_id",
        )
        .bind(basket_item_id)
        .bind(basket_id)
        .bind(user_id)
        .fetch_optional(&mut *self.transaction)
        .await?)
    }
}
