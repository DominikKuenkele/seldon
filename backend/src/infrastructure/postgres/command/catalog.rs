use async_trait::async_trait;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::domain::{command::ItemCatalog, error::StorageError};

#[async_trait]
impl ItemCatalog for PgCommandUnitOfWork {
    #[tracing::instrument(skip_all, name = "db.catalog.upsert")]
    async fn upsert(
        &mut self,
        canonical_name: &str,
        display_name: &str,
    ) -> Result<Uuid, StorageError> {
        Ok(sqlx::query_scalar(
            "INSERT INTO items (id, canonical_name, display_name) VALUES ($1, $2, $3) \
             ON CONFLICT (canonical_name) DO UPDATE SET display_name = items.display_name \
             RETURNING id",
        )
        .bind(Uuid::new_v4())
        .bind(canonical_name)
        .bind(display_name)
        .fetch_one(&mut *self.transaction)
        .await?)
    }
}
