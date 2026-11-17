use async_trait::async_trait;
use sqlx::types::Json;
use uuid::Uuid;

use super::PgCommandUnitOfWork;

type SyncChangeRow = (
    i64,
    Uuid,
    EntityType,
    Uuid,
    ChangeOperation,
    i64,
    Option<Json<serde_json::Value>>,
    i64,
);
use crate::{
    domain::{command::ChangeLog, error::StorageError},
    entities::{
        basket::{BasketItemSnapshot, BasketSnapshot},
        shop::{ShopLocation, ShopSnapshot},
        sync::{Change, ChangedEntity},
    },
    infrastructure::postgres::enums::{ChangeOperation, EntityType},
};
use serde::{Deserialize, Serialize};

#[async_trait]
impl ChangeLog for PgCommandUnitOfWork {
    #[tracing::instrument(skip_all, name = "db.change_log.append")]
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
                moved_out,
            } => (
                EntityType::Basket,
                *id,
                *version,
                snapshot
                    .as_ref()
                    .map(|snapshot| SnapshotJson::from_basket(snapshot, moved_out)),
            ),
            ChangedEntity::Shop {
                id,
                version,
                snapshot,
            } => (
                EntityType::Shop,
                *id,
                *version,
                snapshot.as_ref().map(SnapshotJson::from_shop),
            ),
        };
        let operation = if snapshot.is_some() {
            ChangeOperation::Upsert
        } else {
            ChangeOperation::Delete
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
    #[tracing::instrument(skip_all, name = "db.change_log.changes_after")]
    async fn changes_after(
        &mut self,
        user_id: Uuid,
        after_cursor: i64,
        limit: i64,
    ) -> Result<Vec<Change>, StorageError> {
        let rows: Vec<SyncChangeRow> = sqlx::query_as(
            "SELECT cursor, command_id, entity_type, entity_id, operation, version, snapshot, \
             (EXTRACT(EPOCH FROM created_at) * 1000)::BIGINT \
             FROM sync_changes WHERE user_id = $1 AND cursor > $2 \
             ORDER BY cursor LIMIT $3",
        )
        .bind(user_id)
        .bind(after_cursor)
        .bind(limit)
        .fetch_all(&mut *self.transaction)
        .await?;

        let mut changes = Vec::with_capacity(rows.len());
        for (
            cursor,
            command_id,
            entity_type,
            entity_id,
            operation,
            version,
            snapshot,
            created_at_ms,
        ) in rows
        {
            let mut snapshot: Option<SnapshotJson> = match snapshot {
                Some(Json(value)) if operation == ChangeOperation::Upsert => {
                    Some(serde_json::from_value(value)?)
                }
                _ => None,
            };
            let entity = match entity_type {
                EntityType::Basket => {
                    let moved_out = snapshot
                        .as_mut()
                        .map(|s| std::mem::take(&mut s.moved_out_item_ids))
                        .unwrap_or_default();
                    ChangedEntity::Basket {
                        id: entity_id,
                        version,
                        snapshot: snapshot.map(|s| s.into_basket(entity_id)),
                        moved_out,
                    }
                }
                EntityType::Shop => ChangedEntity::Shop {
                    id: entity_id,
                    version,
                    snapshot: snapshot.map(|s| s.into_shop(entity_id)),
                },
            };
            changes.push(Change {
                cursor,
                command_id,
                created_at_ms,
                entity,
            });
        }
        Ok(changes)
    }

    #[tracing::instrument(skip_all, name = "db.change_log.latest_cursor")]
    async fn latest_cursor(&mut self, user_id: Uuid) -> Result<i64, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT COALESCE(MAX(cursor), 0) FROM sync_changes WHERE user_id = $1",
        )
        .bind(user_id)
        .fetch_one(&mut *self.transaction)
        .await?)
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
    #[serde(skip_serializing_if = "Option::is_none")]
    location: Option<LocationJson>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    moved_out_item_ids: Vec<Uuid>,
}

#[derive(Debug, Serialize, Deserialize)]
struct LocationJson {
    latitude: f64,
    longitude: f64,
}

#[derive(Debug, Default, Serialize, Deserialize)]
#[serde(default)]
struct BasketItemJson {
    id: Uuid,
    canonical_item_id: Uuid,
    name: String,
    amount: String,
}

impl SnapshotJson {
    fn from_basket(snapshot: &BasketSnapshot, moved_out: &[Uuid]) -> Self {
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
                        amount: item.amount.clone(),
                    })
                    .collect(),
            ),
            ordered_canonical_item_ids: None,
            member_count: snapshot.member_count,
            location: None,
            moved_out_item_ids: moved_out.to_vec(),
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
            location: snapshot.location.map(|location| LocationJson {
                latitude: location.latitude,
                longitude: location.longitude,
            }),
            moved_out_item_ids: Vec::new(),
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
                    amount: item.amount,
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
            location: self.location.map(|location| ShopLocation {
                latitude: location.latitude,
                longitude: location.longitude,
            }),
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
        assert_eq!(shop.location, None);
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
            location: Some(crate::entities::shop::ShopLocation {
                latitude: 52.52,
                longitude: 13.405,
            }),
        };

        let stored = serde_json::to_value(SnapshotJson::from_shop(&shop)).unwrap();
        let decoded = serde_json::from_value::<SnapshotJson>(stored)
            .unwrap()
            .into_shop(id);

        assert_eq!(decoded, shop);
    }
}
