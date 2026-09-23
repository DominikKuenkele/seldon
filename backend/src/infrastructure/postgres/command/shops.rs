use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::{
    domain::{command::ShopRepository, error::StorageError},
    entities::shop::ShopSnapshot,
};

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

    async fn snapshot(&mut self, shop_id: Uuid) -> Result<ShopSnapshot, StorageError> {
        let (name, version): (String, i64) =
            sqlx::query_as("SELECT name, version FROM shops WHERE id = $1")
                .bind(shop_id)
                .fetch_one(&mut *self.transaction)
                .await?;
        let ordered_item_ids: Vec<Uuid> = sqlx::query_scalar(
            "SELECT item_id FROM shop_item_order WHERE shop_id = $1 ORDER BY position",
        )
        .bind(shop_id)
        .fetch_all(&mut *self.transaction)
        .await?;
        Ok(ShopSnapshot {
            id: shop_id,
            name,
            version,
            ordered_item_ids,
        })
    }
}
