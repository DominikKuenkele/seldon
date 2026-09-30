use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::{
    domain::{command::BasketRepository, error::StorageError},
    entities::basket::{BasketItemSnapshot, BasketSnapshot},
};

#[async_trait]
impl BasketRepository for PgCommandUnitOfWork {
    #[tracing::instrument(skip_all, name = "db.baskets.version")]
    async fn version(
        &mut self,
        basket_id: Uuid,
        user_id: Uuid,
    ) -> Result<Option<i64>, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT version FROM baskets WHERE id = $1 AND deleted_at IS NULL \
             AND EXISTS (SELECT 1 FROM basket_members m WHERE m.basket_id = $1 AND m.user_id = $2)",
        )
        .bind(basket_id)
        .bind(user_id)
        .fetch_optional(&mut *self.transaction)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.baskets.id_taken")]
    async fn id_taken(&mut self, basket_id: Uuid) -> Result<bool, StorageError> {
        Ok(
            sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM baskets WHERE id = $1)")
                .bind(basket_id)
                .fetch_one(&mut *self.transaction)
                .await?,
        )
    }

    #[tracing::instrument(skip_all, name = "db.baskets.insert")]
    async fn insert(&mut self, basket_id: Uuid, name: &str) -> Result<(), StorageError> {
        sqlx::query("INSERT INTO baskets (id, name) VALUES ($1, $2)")
            .bind(basket_id)
            .bind(name)
            .execute(&mut *self.transaction)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.baskets.soft_delete")]
    async fn soft_delete(&mut self, basket_id: Uuid, user_id: Uuid) -> Result<i64, StorageError> {
        Ok(sqlx::query_scalar(
            "UPDATE baskets SET deleted_at = NOW(), updated_at = NOW(), version = version + 1 \
             WHERE id = $1 AND deleted_at IS NULL \
             AND EXISTS (SELECT 1 FROM basket_members m WHERE m.basket_id = $1 AND m.user_id = $2) RETURNING version",
        )
        .bind(basket_id)
        .bind(user_id)
        .fetch_one(&mut *self.transaction)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.baskets.increment_version")]
    async fn increment_version(
        &mut self,
        basket_id: Uuid,
        user_id: Uuid,
    ) -> Result<i64, StorageError> {
        Ok(sqlx::query_scalar(
            "UPDATE baskets SET version = version + 1, updated_at = NOW() \
             WHERE id = $1 AND deleted_at IS NULL \
             AND EXISTS (SELECT 1 FROM basket_members m WHERE m.basket_id = $1 AND m.user_id = $2) RETURNING version",
        )
        .bind(basket_id)
        .bind(user_id)
        .fetch_one(&mut *self.transaction)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.baskets.snapshot")]
    async fn snapshot(&mut self, basket_id: Uuid) -> Result<BasketSnapshot, StorageError> {
        let (name, version, member_count): (String, i64, i32) = sqlx::query_as(
            "SELECT name, version, \
             (SELECT COUNT(*)::INT FROM basket_members m WHERE m.basket_id = b.id) \
             FROM baskets b WHERE id = $1",
        )
        .bind(basket_id)
        .fetch_one(&mut *self.transaction)
        .await?;
        let items: Vec<(Uuid, Uuid, String)> = sqlx::query_as(
            "SELECT id, item_id, display_name FROM basket_items \
             WHERE basket_id = $1 AND removed_at IS NULL ORDER BY added_at, id",
        )
        .bind(basket_id)
        .fetch_all(&mut *self.transaction)
        .await?;
        Ok(BasketSnapshot {
            id: basket_id,
            name,
            version,
            items: items
                .into_iter()
                .map(|(id, canonical_item_id, name)| BasketItemSnapshot {
                    id,
                    canonical_item_id,
                    name,
                })
                .collect(),
            member_count,
        })
    }
}
