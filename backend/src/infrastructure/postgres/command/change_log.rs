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
        // Deletes store JSON `null`, not SQL NULL.
        let snapshot = Json(match snapshot {
            Some(snapshot) => serde_json::to_value(snapshot)?,
            None => serde_json::Value::Null,
        });
        if recipients.is_empty() {
            return Ok(());
        }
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

/// Fields default, so rows written before a field existed still load.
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

#[cfg(test)]
mod tests {
    use serde_json::json;
    use uuid::Uuid;

    use super::SnapshotJson;

    #[test]
    fn decodes_basket_rows_written_before_member_counts() {
        let id = Uuid::new_v4();
        let item = Uuid::new_v4();
        let stored = json!({
            "id": id, "name": "Weekly", "version": 3,
            "items": [{"id": item, "canonical_item_id": item, "name": "Milk"}],
        });

        let basket = serde_json::from_value::<SnapshotJson>(stored)
            .unwrap()
            .into_basket(id);

        assert_eq!(basket.version, 3);
        assert_eq!(basket.items.len(), 1);
        assert_eq!(basket.member_count, 0);
    }

    #[test]
    fn decodes_shop_rows_without_an_order_yet() {
        let id = Uuid::new_v4();
        let stored = json!({"id": id, "name": "Aldi", "version": 1});

        let shop = serde_json::from_value::<SnapshotJson>(stored)
            .unwrap()
            .into_shop(id);

        assert!(shop.ordered_item_ids.is_empty());
    }

    #[test]
    fn stored_snapshot_survives_a_round_trip() {
        let id = Uuid::new_v4();
        let shop = crate::entities::shop::ShopSnapshot {
            id,
            name: "Aldi".to_string(),
            version: 4,
            ordered_item_ids: vec![Uuid::new_v4(), Uuid::new_v4()],
            member_count: 2,
        };

        let stored = serde_json::to_value(SnapshotJson::from_shop(&shop)).unwrap();
        let decoded = serde_json::from_value::<SnapshotJson>(stored)
            .unwrap()
            .into_shop(id);

        assert_eq!(decoded, shop);
    }
}
