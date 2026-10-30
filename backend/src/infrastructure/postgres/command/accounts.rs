use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::{
    domain::{command::AccountRepository, error::StorageError},
    entities::membership::SharedEntity,
    infrastructure::postgres::enums::UserKindColumn,
};

#[async_trait]
impl AccountRepository for PgCommandUnitOfWork {
    #[tracing::instrument(skip_all, name = "db.accounts.is_guest")]
    async fn is_guest(&mut self, user_id: Uuid) -> Result<bool, StorageError> {
        // Locked, so a sign-up can't upgrade a guest that is about to be merged and deleted.
        let kind: Option<UserKindColumn> =
            sqlx::query_scalar("SELECT kind FROM users WHERE id = $1 FOR UPDATE")
                .bind(user_id)
                .fetch_optional(&mut *self.transaction)
                .await?;
        Ok(kind == Some(UserKindColumn::Anonymous))
    }

    #[tracing::instrument(skip_all, name = "db.accounts.verified_email")]
    async fn verified_email(&mut self, user_id: Uuid) -> Result<Option<String>, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT email FROM users WHERE id = $1 AND email_verified AND email IS NOT NULL",
        )
        .bind(user_id)
        .fetch_optional(&mut *self.transaction)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.accounts.memberships")]
    async fn memberships(&mut self, user_id: Uuid) -> Result<Vec<SharedEntity>, StorageError> {
        let baskets: Vec<Uuid> = sqlx::query_scalar(
            "SELECT m.basket_id FROM basket_members m \
                 JOIN baskets b ON b.id = m.basket_id AND b.deleted_at IS NULL \
                 WHERE m.user_id = $1",
        )
        .bind(user_id)
        .fetch_all(&mut *self.transaction)
        .await?;
        let shops: Vec<Uuid> = sqlx::query_scalar(
            "SELECT m.shop_id FROM shop_members m \
                 JOIN shops s ON s.id = m.shop_id AND s.deleted_at IS NULL \
                 WHERE m.user_id = $1",
        )
        .bind(user_id)
        .fetch_all(&mut *self.transaction)
        .await?;
        Ok(baskets
            .into_iter()
            .map(SharedEntity::Basket)
            .chain(shops.into_iter().map(SharedEntity::Shop))
            .collect())
    }

    #[tracing::instrument(skip_all, name = "db.accounts.transfer_history")]
    async fn transfer_history(&mut self, from: Uuid, to: Uuid) -> Result<(), StorageError> {
        sqlx::query("UPDATE consumption_history SET user_id = $2 WHERE user_id = $1")
            .bind(from)
            .bind(to)
            .execute(&mut *self.transaction)
            .await?;
        sqlx::query(
            "INSERT INTO processed_commands (user_id, command_id, outcome, processed_at) \
             SELECT $2, command_id, outcome, processed_at FROM processed_commands \
             WHERE user_id = $1 ON CONFLICT DO NOTHING",
        )
        .bind(from)
        .bind(to)
        .execute(&mut *self.transaction)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.accounts.delete_user")]
    async fn delete_user(&mut self, user_id: Uuid) -> Result<(), StorageError> {
        sqlx::query("DELETE FROM users WHERE id = $1")
            .bind(user_id)
            .execute(&mut *self.transaction)
            .await?;
        Ok(())
    }
}
