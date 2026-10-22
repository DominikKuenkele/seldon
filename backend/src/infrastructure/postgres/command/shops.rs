use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use sqlx::types::Json;

use crate::{
    domain::{command::ShopRepository, error::StorageError},
    entities::{
        shop::{ShopLocation, ShopSnapshot},
        sync::ChangedEntity,
    },
};

#[async_trait]
impl ShopRepository for PgCommandUnitOfWork {
    #[tracing::instrument(skip_all, name = "db.shops.version")]
    async fn version(&mut self, shop_id: Uuid, user_id: Uuid) -> Result<Option<i64>, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT version FROM shops WHERE id = $1 AND deleted_at IS NULL \
             AND EXISTS (SELECT 1 FROM shop_members m WHERE m.shop_id = $1 AND m.user_id = $2)",
        )
        .bind(shop_id)
        .bind(user_id)
        .fetch_optional(&mut *self.transaction)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.shops.id_taken")]
    async fn id_taken(&mut self, shop_id: Uuid) -> Result<bool, StorageError> {
        Ok(
            sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM shops WHERE id = $1)")
                .bind(shop_id)
                .fetch_one(&mut *self.transaction)
                .await?,
        )
    }

    #[tracing::instrument(skip_all, name = "db.shops.insert")]
    async fn insert(&mut self, shop_id: Uuid, name: &str) -> Result<(), StorageError> {
        sqlx::query("INSERT INTO shops (id, name) VALUES ($1, $2)")
            .bind(shop_id)
            .bind(name)
            .execute(&mut *self.transaction)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.shops.rename")]
    async fn rename(
        &mut self,
        shop_id: Uuid,
        user_id: Uuid,
        name: &str,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "UPDATE shops SET name = $3, updated_at = NOW() \
             WHERE id = $1 AND deleted_at IS NULL \
             AND EXISTS (SELECT 1 FROM shop_members m WHERE m.shop_id = $1 AND m.user_id = $2)",
        )
        .bind(shop_id)
        .bind(user_id)
        .bind(name)
        .execute(&mut *self.transaction)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.shops.soft_delete")]
    async fn soft_delete(&mut self, shop_id: Uuid, user_id: Uuid) -> Result<i64, StorageError> {
        Ok(sqlx::query_scalar(
            "UPDATE shops SET deleted_at = NOW(), updated_at = NOW(), version = version + 1 \
             WHERE id = $1 AND deleted_at IS NULL \
             AND EXISTS (SELECT 1 FROM shop_members m WHERE m.shop_id = $1 AND m.user_id = $2) RETURNING version",
        )
        .bind(shop_id)
        .bind(user_id)
        .fetch_one(&mut *self.transaction)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.shops.increment_version")]
    async fn increment_version(
        &mut self,
        shop_id: Uuid,
        user_id: Uuid,
    ) -> Result<i64, StorageError> {
        Ok(sqlx::query_scalar(
            "UPDATE shops SET version = version + 1, updated_at = NOW() \
             WHERE id = $1 AND deleted_at IS NULL \
             AND EXISTS (SELECT 1 FROM shop_members m WHERE m.shop_id = $1 AND m.user_id = $2) RETURNING version",
        )
        .bind(shop_id)
        .bind(user_id)
        .fetch_one(&mut *self.transaction)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.shops.name")]
    async fn name(&mut self, shop_id: Uuid) -> Result<String, StorageError> {
        Ok(sqlx::query_scalar("SELECT name FROM shops WHERE id = $1")
            .bind(shop_id)
            .fetch_one(&mut *self.transaction)
            .await?)
    }

    #[tracing::instrument(skip_all, name = "db.shops.location")]
    async fn location(&mut self, shop_id: Uuid) -> Result<Option<ShopLocation>, StorageError> {
        let coordinates: (Option<f64>, Option<f64>) =
            sqlx::query_as("SELECT latitude, longitude FROM shops WHERE id = $1")
                .bind(shop_id)
                .fetch_one(&mut *self.transaction)
                .await?;
        Ok(location_of(coordinates))
    }

    #[tracing::instrument(skip_all, name = "db.shops.set_location")]
    async fn set_location(
        &mut self,
        shop_id: Uuid,
        user_id: Uuid,
        location: Option<ShopLocation>,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "UPDATE shops SET latitude = $3, longitude = $4, updated_at = NOW() \
             WHERE id = $1 AND deleted_at IS NULL \
             AND EXISTS (SELECT 1 FROM shop_members m WHERE m.shop_id = $1 AND m.user_id = $2)",
        )
        .bind(shop_id)
        .bind(user_id)
        .bind(location.map(|location| location.latitude))
        .bind(location.map(|location| location.longitude))
        .execute(&mut *self.transaction)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.shops.current_state")]
    async fn current_state(&mut self, shop_id: Uuid) -> Result<ChangedEntity, StorageError> {
        let (name, version, deleted, member_count, latitude, longitude): (
            String,
            i64,
            bool,
            i32,
            Option<f64>,
            Option<f64>,
        ) = sqlx::query_as(
            "SELECT name, version, deleted_at IS NOT NULL, \
             (SELECT COUNT(*)::INT FROM shop_members m WHERE m.shop_id = s.id), \
             latitude, longitude \
             FROM shops s WHERE id = $1",
        )
        .bind(shop_id)
        .fetch_one(&mut *self.transaction)
        .await?;
        if deleted {
            return Ok(ChangedEntity::Shop {
                id: shop_id,
                version,
                snapshot: None,
            });
        }
        let order: Option<Json<Option<Vec<Uuid>>>> = sqlx::query_scalar(
            "SELECT snapshot -> 'ordered_canonical_item_ids' FROM sync_changes \
             WHERE entity_id = $1 AND entity_type = 'shop' AND operation = 'upsert' \
             ORDER BY cursor DESC LIMIT 1",
        )
        .bind(shop_id)
        .fetch_optional(&mut *self.transaction)
        .await?;
        Ok(ChangedEntity::Shop {
            id: shop_id,
            version,
            snapshot: Some(ShopSnapshot {
                id: shop_id,
                name,
                version,
                ordered_item_ids: order.and_then(|Json(order)| order).unwrap_or_default(),
                member_count,
                location: location_of((latitude, longitude)),
            }),
        })
    }
}

fn location_of((latitude, longitude): (Option<f64>, Option<f64>)) -> Option<ShopLocation> {
    Some(ShopLocation {
        latitude: latitude?,
        longitude: longitude?,
    })
}
