use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::{
    domain::{command::BasketRepository, error::StorageError},
    entities::{
        basket::{BasketItemSnapshot, BasketSnapshot},
        sync::ChangedEntity,
    },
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

    #[tracing::instrument(skip_all, name = "db.baskets.rename")]
    async fn rename(
        &mut self,
        basket_id: Uuid,
        user_id: Uuid,
        name: &str,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "UPDATE baskets SET name = $3, updated_at = NOW() \
             WHERE id = $1 AND deleted_at IS NULL \
             AND EXISTS (SELECT 1 FROM basket_members m WHERE m.basket_id = $1 AND m.user_id = $2)",
        )
        .bind(basket_id)
        .bind(user_id)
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

    #[tracing::instrument(skip_all, name = "db.baskets.current_state")]
    async fn current_state(&mut self, basket_id: Uuid) -> Result<ChangedEntity, StorageError> {
        let (name, version, deleted, member_count): (String, i64, bool, i32) = sqlx::query_as(
            "SELECT name, version, deleted_at IS NOT NULL, \
             (SELECT COUNT(*)::INT FROM basket_members m WHERE m.basket_id = b.id) \
             FROM baskets b WHERE id = $1",
        )
        .bind(basket_id)
        .fetch_one(&mut *self.transaction)
        .await?;
        if deleted {
            return Ok(ChangedEntity::Basket {
                id: basket_id,
                version,
                snapshot: None,
                moved_out: Vec::new(),
            });
        }
        let items: Vec<(Uuid, Uuid, String, String)> = sqlx::query_as(
            "SELECT id, item_id, display_name, amount FROM basket_items \
             WHERE basket_id = $1 AND removed_at IS NULL ORDER BY added_at, id",
        )
        .bind(basket_id)
        .fetch_all(&mut *self.transaction)
        .await?;
        Ok(ChangedEntity::Basket {
            id: basket_id,
            version,
            snapshot: Some(BasketSnapshot {
                id: basket_id,
                name,
                version,
                items: items
                    .into_iter()
                    .map(|(id, canonical_item_id, name, amount)| BasketItemSnapshot {
                        id,
                        canonical_item_id,
                        name,
                        amount,
                    })
                    .collect(),
                member_count,
            }),
            moved_out: Vec::new(),
        })
    }
}
