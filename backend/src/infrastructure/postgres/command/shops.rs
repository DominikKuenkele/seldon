use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::domain::{command::ShopRepository, error::StorageError};

#[async_trait]
impl ShopRepository for PgCommandUnitOfWork {
    async fn version(
        &mut self,
        shop_id: Uuid,
        owner_id: Uuid,
    ) -> Result<Option<i64>, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT version FROM shops WHERE id = $1 AND owner_id = $2 AND deleted_at IS NULL",
        )
        .bind(shop_id)
        .bind(owner_id)
        .fetch_optional(&mut *self.transaction)
        .await?)
    }

    async fn insert(
        &mut self,
        shop_id: Uuid,
        owner_id: Uuid,
        name: &str,
    ) -> Result<(), StorageError> {
        sqlx::query("INSERT INTO shops (id, owner_id, name) VALUES ($1, $2, $3)")
            .bind(shop_id)
            .bind(owner_id)
            .bind(name)
            .execute(&mut *self.transaction)
            .await?;
        Ok(())
    }

    async fn soft_delete(&mut self, shop_id: Uuid, owner_id: Uuid) -> Result<i64, StorageError> {
        Ok(sqlx::query_scalar(
            "UPDATE shops SET deleted_at = NOW(), updated_at = NOW(), version = version + 1 \
             WHERE id = $1 AND owner_id = $2 AND deleted_at IS NULL RETURNING version",
        )
        .bind(shop_id)
        .bind(owner_id)
        .fetch_one(&mut *self.transaction)
        .await?)
    }

    async fn increment_version(
        &mut self,
        shop_id: Uuid,
        owner_id: Uuid,
    ) -> Result<i64, StorageError> {
        Ok(sqlx::query_scalar(
            "UPDATE shops SET version = version + 1, updated_at = NOW() \
             WHERE id = $1 AND owner_id = $2 AND deleted_at IS NULL RETURNING version",
        )
        .bind(shop_id)
        .bind(owner_id)
        .fetch_one(&mut *self.transaction)
        .await?)
    }

    async fn name(&mut self, shop_id: Uuid) -> Result<String, StorageError> {
        Ok(sqlx::query_scalar("SELECT name FROM shops WHERE id = $1")
            .bind(shop_id)
            .fetch_one(&mut *self.transaction)
            .await?)
    }
}
