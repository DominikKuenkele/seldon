use async_trait::async_trait;
use sqlx::types::Json;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::{
    domain::{command::ChangeLog, error::StorageError},
    entities::{
        basket::{BasketItemSnapshot, BasketSnapshot},
        shop::ShopSnapshot,
        sync::ChangedEntity,
    },
};
use serde::{Deserialize, Serialize};

pub(super) const ENTITY_BASKET: &str = "basket";
pub(super) const ENTITY_SHOP: &str = "shop";
const OPERATION_UPSERT: &str = "upsert";
pub(super) const OPERATION_DELETE: &str = "delete";

#[async_trait]
impl ChangeLog for PgCommandUnitOfWork {
    async fn append(
        &mut self,
        recipients: &[Uuid],
        command_id: Uuid,
        entity: &ChangedEntity,
    ) -> Result<(), StorageError> {
        let (entity_type, entity_id, version, snapshot) = match entity {
            ChangedEntity::Basket {
                id,
                version,
                snapshot,
            } => (
                ENTITY_BASKET,
                *id,
                *version,
                snapshot.as_ref().map(SnapshotJson::from_basket),
            ),
            ChangedEntity::Shop {
                id,
                version,
                snapshot,
            } => (
                ENTITY_SHOP,
                *id,
                *version,
                snapshot.as_ref().map(SnapshotJson::from_shop),
            ),
        };
        let operation = if snapshot.is_some() {
            OPERATION_UPSERT
        } else {
            OPERATION_DELETE
        };
        // Deletes store a JSON `null` snapshot, not SQL NULL.
        let snapshot = Json(match snapshot {
            Some(snapshot) => serde_json::to_value(snapshot)?,
            None => serde_json::Value::Null,
        });
        if recipients.is_empty() {
            return Ok(());
        }
        // One row per recipient: each user's log gets its own cursor.
        sqlx::query(
            "INSERT INTO sync_changes \
             (user_id, command_id, entity_type, entity_id, operation, version, snapshot) \
             SELECT recipient, $2, $3, $4, $5, $6, $7 FROM UNNEST($1::UUID[]) AS recipient",
        )
        .bind(recipients)
        .bind(command_id)
        .bind(entity_type)
        .bind(entity_id)
        .bind(operation)
        .bind(version)
        .bind(snapshot)
        .execute(&mut *self.transaction)
        .await?;
        Ok(())
    }
}

/// Stored shape of `sync_changes.snapshot`. One struct for both entity
/// types (only the relevant fields are written), with every field
/// defaulted so older rows missing a field still load.
#[derive(Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub(super) struct SnapshotJson {
    id: Uuid,
    name: String,
    version: i64,
    #[serde(skip_serializing_if = "Option::is_none")]
    items: Option<Vec<BasketItemJson>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    ordered_canonical_item_ids: Option<Vec<Uuid>>,
    /// 0 in rows written before member counts existed.
    member_count: i32,
}

#[derive(Debug, Default, Serialize, Deserialize)]
#[serde(default)]
struct BasketItemJson {
    id: Uuid,
    canonical_item_id: Uuid,
    name: String,
}

impl SnapshotJson {
    fn from_basket(snapshot: &BasketSnapshot) -> Self {
        Self {
            id: snapshot.id,
            name: snapshot.name.clone(),
            version: snapshot.version,
            items: Some(
                snapshot
                    .items
                    .iter()
                    .map(|item| BasketItemJson {
                        id: item.id,
                        canonical_item_id: item.canonical_item_id,
                        name: item.name.clone(),
                    })
                    .collect(),
            ),
            ordered_canonical_item_ids: None,
            member_count: snapshot.member_count,
        }
    }

    fn from_shop(snapshot: &ShopSnapshot) -> Self {
        Self {
            id: snapshot.id,
            name: snapshot.name.clone(),
            version: snapshot.version,
            items: None,
            ordered_canonical_item_ids: Some(snapshot.ordered_item_ids.clone()),
            member_count: snapshot.member_count,
        }
    }

    pub(super) fn into_basket(self, entity_id: Uuid) -> BasketSnapshot {
        BasketSnapshot {
            id: entity_id,
            name: self.name,
            version: self.version,
            items: self
                .items
                .unwrap_or_default()
                .into_iter()
                .map(|item| BasketItemSnapshot {
                    id: item.id,
                    canonical_item_id: item.canonical_item_id,
                    name: item.name,
                })
                .collect(),
            member_count: self.member_count,
        }
    }

    pub(super) fn into_shop(self, entity_id: Uuid) -> ShopSnapshot {
        ShopSnapshot {
            id: entity_id,
            name: self.name,
            version: self.version,
            ordered_item_ids: self.ordered_canonical_item_ids.unwrap_or_default(),
            member_count: self.member_count,
        }
    }
}
