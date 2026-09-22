use std::collections::{HashMap, HashSet};

use serde_json::{Value, json};
use sqlx::{PgPool, Postgres, Transaction, types::Json};
use uuid::Uuid;

use crate::{
    domain::graph,
    entities::protocol::sync::{
        BasketChange, BasketItemSnapshot, BasketSnapshot, ChangeEnvelope, CommandEnvelope,
        CommandResult, PullChangesResponse, ShopChange, ShopSnapshot, change_envelope::Change,
        command_envelope::Command,
    },
};

pub struct Handler {
    pool: PgPool,
}

/// One row to append to `sync_changes`, bundled to keep `append_change`'s
/// argument count down.
struct ChangeRecord<'a> {
    entity_type: &'a str,
    entity_id: Uuid,
    operation: &'a str,
    version: i64,
    snapshot: Value,
}

type SyncChangeRow = (i64, Uuid, String, Uuid, String, i64, Option<Json<Value>>);

#[derive(Debug)]
pub enum CommandError {
    InvalidEntityId,
    MissingCommand,
    Database(sqlx::Error),
}

impl From<sqlx::Error> for CommandError {
    fn from(error: sqlx::Error) -> Self {
        Self::Database(error)
    }
}

impl Handler {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }

    pub async fn execute(
        &self,
        user_id: Uuid,
        command: &CommandEnvelope,
    ) -> Result<CommandResult, CommandError> {
        // A malformed command_id/entity id is a client error, not a server
        // failure: reject it so the batch keeps processing and the client
        // stops retrying it forever.
        let command_id = match Uuid::parse_str(&command.command_id) {
            Ok(id) => id,
            Err(_) => {
                return Ok(rejected(
                    command.command_id.clone(),
                    "invalid_command_id",
                    "command_id is not a valid UUID",
                ));
            }
        };
        let mut transaction = self.pool.begin().await?;

        // Serializes all of one user's commands (across however many devices
        // they run) for the lifetime of this transaction: without this, two
        // concurrent commands can both read the same expected_version before
        // either commits and both get applied, and their sync_changes rows
        // (cursor is allocated at INSERT time, not commit time) can commit
        // out of order, permanently skipping one from a client that already
        // advanced past the higher cursor. Scoped per-user, not global,
        // since pull_changes only ever orders/filters within one user_id.
        sqlx::query("SELECT pg_advisory_xact_lock(hashtextextended($1::text, 0))")
            .bind(user_id)
            .execute(&mut *transaction)
            .await?;

        let claimed = sqlx::query(
            "INSERT INTO processed_commands (user_id, command_id, outcome) \
             VALUES ($1, $2, $3) ON CONFLICT DO NOTHING",
        )
        .bind(user_id)
        .bind(command_id)
        .bind(Json(json!({"status": 0})))
        .execute(&mut *transaction)
        .await?
        .rows_affected()
            == 1;

        if !claimed {
            let stored: Json<Value> = sqlx::query_scalar(
                "SELECT outcome FROM processed_commands WHERE user_id = $1 AND command_id = $2",
            )
            .bind(user_id)
            .bind(command_id)
            .fetch_one(&mut *transaction)
            .await?;
            transaction.commit().await?;
            return Ok(result_from_json(command.command_id.clone(), stored.0));
        }

        let result = self
            .execute_claimed(&mut transaction, user_id, command_id, command)
            .await;
        let result = match result {
            Ok(result) => result,
            // Client-supplied ids/payload were invalid: reject instead of
            // erroring, so the command doesn't get retried forever.
            Err(CommandError::InvalidEntityId) => rejected(
                command.command_id.clone(),
                "invalid_entity_id",
                "One or more entity ids are not valid UUIDs",
            ),
            Err(CommandError::MissingCommand) => rejected(
                command.command_id.clone(),
                "missing_command",
                "Command payload is empty",
            ),
            Err(other) => return Err(other),
        };
        let outcome = result_json(&result);
        sqlx::query(
            "UPDATE processed_commands SET outcome = $3 \
             WHERE user_id = $1 AND command_id = $2",
        )
        .bind(user_id)
        .bind(command_id)
        .bind(Json(outcome))
        .execute(&mut *transaction)
        .await?;

        transaction.commit().await?;
        Ok(result)
    }

    async fn execute_claimed(
        &self,
        transaction: &mut Transaction<'_, Postgres>,
        user_id: Uuid,
        command_id: Uuid,
        envelope: &CommandEnvelope,
    ) -> Result<CommandResult, CommandError> {
        let result = match envelope
            .command
            .as_ref()
            .ok_or(CommandError::MissingCommand)?
        {
            Command::CreateBasket(command) => {
                let basket_id = parse_uuid(&command.basket_id)?;
                sqlx::query("INSERT INTO baskets (id, owner_id, name) VALUES ($1, $2, $3)")
                    .bind(basket_id)
                    .bind(user_id)
                    .bind(command.name.trim())
                    .execute(&mut **transaction)
                    .await?;
                self.append_change(
                    transaction,
                    user_id,
                    command_id,
                    ChangeRecord {
                        entity_type: "basket",
                        entity_id: basket_id,
                        operation: "upsert",
                        version: 1,
                        snapshot: json!({"id": basket_id, "name": command.name.trim(), "version": 1, "items": []}),
                    },
                )
                .await?;
                accepted(envelope.command_id.clone())
            }
            Command::DeleteBasket(command) => {
                let basket_id = parse_uuid(&command.basket_id)?;
                match check_basket_version(transaction, basket_id, user_id).await? {
                    None => {
                        return Ok(rejected(
                            envelope.command_id.clone(),
                            "basket_not_found",
                            "Basket does not exist",
                        ));
                    }
                    Some(current) if current != command.expected_version => {
                        return Ok(version_conflict(envelope.command_id.clone(), current));
                    }
                    Some(_) => {
                        let version: i64 = sqlx::query_scalar(
                            "UPDATE baskets SET deleted_at = NOW(), updated_at = NOW(), version = version + 1 \
                             WHERE id = $1 AND owner_id = $2 AND deleted_at IS NULL RETURNING version",
                        )
                        .bind(basket_id)
                        .bind(user_id)
                        .fetch_one(&mut **transaction)
                        .await?;
                        self.append_change(
                            transaction,
                            user_id,
                            command_id,
                            ChangeRecord {
                                entity_type: "basket",
                                entity_id: basket_id,
                                operation: "delete",
                                version,
                                snapshot: Value::Null,
                            },
                        )
                        .await?;
                    }
                }
                accepted(envelope.command_id.clone())
            }
            Command::CreateShop(command) => {
                let shop_id = parse_uuid(&command.shop_id)?;
                sqlx::query("INSERT INTO shops (id, owner_id, name) VALUES ($1, $2, $3)")
                    .bind(shop_id)
                    .bind(user_id)
                    .bind(command.name.trim())
                    .execute(&mut **transaction)
                    .await?;
                self.append_change(
                    transaction,
                    user_id,
                    command_id,
                    ChangeRecord {
                        entity_type: "shop",
                        entity_id: shop_id,
                        operation: "upsert",
                        version: 1,
                        snapshot: json!({"id": shop_id, "name": command.name.trim(), "version": 1, "ordered_canonical_item_ids": []}),
                    },
                )
                .await?;
                accepted(envelope.command_id.clone())
            }
            Command::DeleteShop(command) => {
                let shop_id = parse_uuid(&command.shop_id)?;
                match check_shop_version(transaction, shop_id, user_id).await? {
                    None => {
                        return Ok(rejected(
                            envelope.command_id.clone(),
                            "shop_not_found",
                            "Shop does not exist",
                        ));
                    }
                    Some(current) if current != command.expected_version => {
                        return Ok(version_conflict(envelope.command_id.clone(), current));
                    }
                    Some(_) => {
                        let version: i64 = sqlx::query_scalar(
                            "UPDATE shops SET deleted_at = NOW(), updated_at = NOW(), version = version + 1 \
                             WHERE id = $1 AND owner_id = $2 AND deleted_at IS NULL RETURNING version",
                        )
                        .bind(shop_id)
                        .bind(user_id)
                        .fetch_one(&mut **transaction)
                        .await?;
                        self.append_change(
                            transaction,
                            user_id,
                            command_id,
                            ChangeRecord {
                                entity_type: "shop",
                                entity_id: shop_id,
                                operation: "delete",
                                version,
                                snapshot: Value::Null,
                            },
                        )
                        .await?;
                    }
                }
                accepted(envelope.command_id.clone())
            }
            Command::AddBasketItem(command) => {
                let basket_id = parse_uuid(&command.basket_id)?;
                let basket_item_id = parse_uuid(&command.basket_item_id)?;
                let display_name = command.item_name.trim();
                if display_name.is_empty() {
                    return Ok(rejected(
                        envelope.command_id.clone(),
                        "invalid_item_name",
                        "Item name cannot be empty",
                    ));
                }
                match check_basket_version(transaction, basket_id, user_id).await? {
                    None => {
                        return Ok(rejected(
                            envelope.command_id.clone(),
                            "basket_not_found",
                            "Basket does not exist",
                        ));
                    }
                    Some(current) if current != command.expected_basket_version => {
                        return Ok(version_conflict(envelope.command_id.clone(), current));
                    }
                    Some(_) => {}
                }

                let canonical_name = crate::libs::text::canonical_name(display_name);
                let item_id: Uuid = sqlx::query_scalar(
                    "INSERT INTO items (id, canonical_name, display_name) VALUES ($1, $2, $3) \
                     ON CONFLICT (canonical_name) DO UPDATE SET display_name = items.display_name \
                     RETURNING id",
                )
                .bind(Uuid::new_v4())
                .bind(canonical_name)
                .bind(display_name)
                .fetch_one(&mut **transaction)
                .await?;

                // Re-adding a previously removed/consumed item should revive its
                // existing row rather than piling up a fresh duplicate row for
                // the same item. The row adopts the client's freshly-generated
                // basket_item_id (via consumption_history's ON UPDATE CASCADE
                // foreign key) so the client and server always agree on the
                // id of the item it just optimistically added, instead of the
                // client only discovering a server-assigned id via a later
                // full pull_changes snapshot. added_at is reset so the
                // reactivated item re-sorts to the end like a genuine fresh
                // add instead of resurrecting its original position.
                let reactivated = sqlx::query(
                    "UPDATE basket_items SET id = $1, removed_at = NULL, display_name = $2, \
                     added_at = NOW(), updated_at = NOW() \
                     WHERE basket_id = $3 AND item_id = $4 AND removed_at IS NOT NULL \
                     AND EXISTS (SELECT 1 FROM baskets WHERE id = $3 AND owner_id = $5 AND deleted_at IS NULL)",
                )
                .bind(basket_item_id)
                .bind(display_name)
                .bind(basket_id)
                .bind(item_id)
                .bind(user_id)
                .execute(&mut **transaction)
                .await?
                .rows_affected()
                    == 1;

                let applied = reactivated
                    || sqlx::query(
                        "INSERT INTO basket_items (id, basket_id, item_id, display_name) \
                         SELECT $1, $2, $3, $4 \
                         WHERE EXISTS (SELECT 1 FROM baskets WHERE id = $2 AND owner_id = $5 AND deleted_at IS NULL) \
                         ON CONFLICT DO NOTHING",
                    )
                    .bind(basket_item_id)
                    .bind(basket_id)
                    .bind(item_id)
                    .bind(display_name)
                    .bind(user_id)
                    .execute(&mut **transaction)
                    .await?
                    .rows_affected()
                        == 1;

                if !applied {
                    return Ok(rejected(
                        envelope.command_id.clone(),
                        "item_already_in_basket",
                        "This item is already in the basket",
                    ));
                }
                let version = increment_basket_version(transaction, basket_id, user_id).await?;
                let snapshot = basket_snapshot(transaction, basket_id).await?;
                self.append_change(
                    transaction,
                    user_id,
                    command_id,
                    ChangeRecord {
                        entity_type: "basket",
                        entity_id: basket_id,
                        operation: "upsert",
                        version,
                        snapshot,
                    },
                )
                .await?;
                accepted(envelope.command_id.clone())
            }
            Command::RemoveBasketItem(command) => {
                let basket_id = parse_uuid(&command.basket_id)?;
                let basket_item_id = parse_uuid(&command.basket_item_id)?;
                match check_basket_version(transaction, basket_id, user_id).await? {
                    None => {
                        return Ok(rejected(
                            envelope.command_id.clone(),
                            "basket_not_found",
                            "Basket does not exist",
                        ));
                    }
                    Some(current) if current != command.expected_basket_version => {
                        return Ok(version_conflict(envelope.command_id.clone(), current));
                    }
                    Some(_) => {}
                }
                let removed = sqlx::query(
                    "UPDATE basket_items SET removed_at = NOW(), updated_at = NOW() \
                     WHERE id = $1 AND basket_id = $2 AND removed_at IS NULL \
                     AND EXISTS (SELECT 1 FROM baskets WHERE id = $2 AND owner_id = $3 AND deleted_at IS NULL)",
                )
                .bind(basket_item_id)
                .bind(basket_id)
                .bind(user_id)
                .execute(&mut **transaction)
                .await?
                .rows_affected()
                    == 1;
                if !removed {
                    return Ok(rejected(
                        envelope.command_id.clone(),
                        "basket_item_not_found",
                        "Basket item does not exist or was already removed",
                    ));
                }
                let version = increment_basket_version(transaction, basket_id, user_id).await?;
                let snapshot = basket_snapshot(transaction, basket_id).await?;
                self.append_change(
                    transaction,
                    user_id,
                    command_id,
                    ChangeRecord {
                        entity_type: "basket",
                        entity_id: basket_id,
                        operation: "upsert",
                        version,
                        snapshot,
                    },
                )
                .await?;
                accepted(envelope.command_id.clone())
            }
            Command::ConsumeBasketItem(command) => {
                let basket_id = parse_uuid(&command.basket_id)?;
                let basket_item_id = parse_uuid(&command.basket_item_id)?;
                let shop_id = parse_uuid(&command.shop_id)?;
                let shop_exists: bool = sqlx::query_scalar(
                    "SELECT EXISTS (SELECT 1 FROM shops WHERE id = $1 AND owner_id = $2 AND deleted_at IS NULL)",
                )
                .bind(shop_id)
                .bind(user_id)
                .fetch_one(&mut **transaction)
                .await?;
                if !shop_exists {
                    return Ok(rejected(
                        envelope.command_id.clone(),
                        "shop_not_found",
                        "Shop does not exist",
                    ));
                }
                match check_basket_version(transaction, basket_id, user_id).await? {
                    None => {
                        return Ok(rejected(
                            envelope.command_id.clone(),
                            "basket_not_found",
                            "Basket does not exist",
                        ));
                    }
                    Some(current) if current != command.expected_basket_version => {
                        return Ok(version_conflict(envelope.command_id.clone(), current));
                    }
                    Some(_) => {}
                }
                let consumed: Option<Uuid> = sqlx::query_scalar(
                    "UPDATE basket_items SET removed_at = NOW(), updated_at = NOW() \
                     WHERE id = $1 AND basket_id = $2 AND removed_at IS NULL \
                     AND EXISTS (SELECT 1 FROM baskets WHERE id = $2 AND owner_id = $3 AND deleted_at IS NULL) \
                     RETURNING item_id",
                )
                .bind(basket_item_id)
                .bind(basket_id)
                .bind(user_id)
                .fetch_optional(&mut **transaction)
                .await?;
                let Some(item_id) = consumed else {
                    return Ok(rejected(
                        envelope.command_id.clone(),
                        "basket_item_not_found",
                        "Basket item does not exist or was already removed",
                    ));
                };
                // Previous item consumed in this same basket, if any —
                // looked up before inserting this event's own history
                // row so it doesn't see itself.
                let previous_item_id: Option<Uuid> = sqlx::query_scalar(
                    "SELECT bi.item_id FROM consumption_history ch \
                     JOIN basket_items bi ON bi.id = ch.basket_item_id \
                     WHERE ch.basket_id = $1 \
                     ORDER BY ch.sequence DESC LIMIT 1",
                )
                .bind(basket_id)
                .fetch_optional(&mut **transaction)
                .await?;

                sqlx::query(
                    "INSERT INTO consumption_history (id, user_id, basket_id, basket_item_id, shop_id) \
                     VALUES ($1, $2, $3, $4, $5)",
                )
                .bind(Uuid::new_v4())
                .bind(user_id)
                .bind(basket_id)
                .bind(basket_item_id)
                .bind(shop_id)
                .execute(&mut **transaction)
                .await?;

                let version = increment_basket_version(transaction, basket_id, user_id).await?;
                let snapshot = basket_snapshot(transaction, basket_id).await?;
                self.append_change(
                    transaction,
                    user_id,
                    command_id,
                    ChangeRecord {
                        entity_type: "basket",
                        entity_id: basket_id,
                        operation: "upsert",
                        version,
                        snapshot,
                    },
                )
                .await?;

                if let Some(previous_item_id) = previous_item_id
                    && previous_item_id != item_id
                {
                    sqlx::query(
                        "INSERT INTO shop_item_transitions (shop_id, from_item_id, to_item_id, weight) \
                         VALUES ($1, $2, $3, 1) \
                         ON CONFLICT (shop_id, from_item_id, to_item_id) \
                         DO UPDATE SET weight = shop_item_transitions.weight + 1",
                    )
                    .bind(shop_id)
                    .bind(previous_item_id)
                    .bind(item_id)
                    .execute(&mut **transaction)
                    .await?;
                }

                self.resolve_shop_order(transaction, user_id, command_id, shop_id, item_id)
                    .await?;
                accepted(envelope.command_id.clone())
            }
        };
        Ok(result)
    }

    pub async fn pull_changes(
        &self,
        user_id: Uuid,
        after_cursor: i64,
        limit: u32,
    ) -> Result<PullChangesResponse, CommandError> {
        let limit = limit.clamp(1, 500) as i64;
        let rows: Vec<SyncChangeRow> = sqlx::query_as(
            "SELECT cursor, command_id, entity_type, entity_id, operation, version, snapshot \
             FROM sync_changes WHERE user_id = $1 AND cursor > $2 \
             ORDER BY cursor LIMIT $3",
        )
        .bind(user_id)
        .bind(after_cursor)
        .bind(limit + 1)
        .fetch_all(&self.pool)
        .await?;

        let has_more = rows.len() as i64 > limit;
        let mut changes = Vec::new();
        for (cursor, command_id, entity_type, entity_id, operation, version, snapshot) in
            rows.into_iter().take(limit as usize)
        {
            let operation_code = if operation == "delete" { 2 } else { 1 };
            let change = match entity_type.as_str() {
                "basket" => Change::Basket(BasketChange {
                    operation: operation_code,
                    snapshot: snapshot
                        .map(|Json(value)| basket_snapshot_from_json(entity_id, value)),
                    basket_id: entity_id.to_string(),
                    version,
                }),
                "shop" => Change::Shop(ShopChange {
                    operation: operation_code,
                    snapshot: snapshot.map(|Json(value)| shop_snapshot_from_json(entity_id, value)),
                    shop_id: entity_id.to_string(),
                    version,
                }),
                _ => continue,
            };
            changes.push(ChangeEnvelope {
                cursor,
                command_id: command_id.to_string(),
                change: Some(change),
            });
        }

        let next_cursor = changes
            .last()
            .map(|change| change.cursor)
            .unwrap_or(after_cursor);
        Ok(PullChangesResponse {
            changes,
            next_cursor,
            has_more,
        })
    }

    async fn append_change(
        &self,
        transaction: &mut Transaction<'_, Postgres>,
        user_id: Uuid,
        command_id: Uuid,
        change: ChangeRecord<'_>,
    ) -> Result<(), sqlx::Error> {
        sqlx::query(
            "INSERT INTO sync_changes \
             (user_id, command_id, entity_type, entity_id, operation, version, snapshot) \
             VALUES ($1, $2, $3, $4, $5, $6, $7)",
        )
        .bind(user_id)
        .bind(command_id)
        .bind(change.entity_type)
        .bind(change.entity_id)
        .bind(change.operation)
        .bind(change.version)
        .bind(Json(change.snapshot))
        .execute(&mut **transaction)
        .await?;
        Ok(())
    }

    /// Re-solves a shop's learned item order after a consumption changes its
    /// transition graph, persists it, and appends the resulting shop
    /// snapshot as a change like any other mutation.
    async fn resolve_shop_order(
        &self,
        transaction: &mut Transaction<'_, Postgres>,
        user_id: Uuid,
        command_id: Uuid,
        shop_id: Uuid,
        current_item_id: Uuid,
    ) -> Result<(), sqlx::Error> {
        let edges: Vec<(Uuid, Uuid, i32)> = sqlx::query_as(
            "SELECT from_item_id, to_item_id, weight FROM shop_item_transitions WHERE shop_id = $1",
        )
        .bind(shop_id)
        .fetch_all(&mut **transaction)
        .await?;

        // The node set is every item that has ever appeared in this shop's
        // transitions, plus the item just consumed — that union is what lets
        // a shop's very first-ever consumption (no edge yet) still get a
        // position, which `graph.keys()` alone would miss.
        let mut graph: HashMap<Uuid, HashMap<Uuid, i32>> = HashMap::new();
        let mut nodes: HashSet<Uuid> = HashSet::new();
        nodes.insert(current_item_id);
        for (from_item_id, to_item_id, weight) in edges {
            nodes.insert(from_item_id);
            nodes.insert(to_item_id);
            graph.entry(to_item_id).or_default().insert(from_item_id, weight);
        }
        // Sorted for determinism: HashSet's iteration order depends on the
        // process's randomly-seeded hasher, which would otherwise make the
        // starting vector fed into graph::solve's fixed-seed shuffles (and
        // therefore the resolved order) vary across server restarts even
        // with byte-identical transition data.
        let mut nodes: Vec<Uuid> = nodes.into_iter().collect();
        nodes.sort();

        let order = graph::solve(&graph, &nodes);

        sqlx::query("DELETE FROM shop_item_order WHERE shop_id = $1")
            .bind(shop_id)
            .execute(&mut **transaction)
            .await?;
        for (position, item_id) in order.iter().enumerate() {
            sqlx::query(
                "INSERT INTO shop_item_order (shop_id, item_id, position) VALUES ($1, $2, $3)",
            )
            .bind(shop_id)
            .bind(item_id)
            .bind(position as i32)
            .execute(&mut **transaction)
            .await?;
        }

        let version = increment_shop_version(transaction, shop_id, user_id).await?;
        let snapshot = shop_snapshot(transaction, shop_id).await?;
        self.append_change(
            transaction,
            user_id,
            command_id,
            ChangeRecord {
                entity_type: "shop",
                entity_id: shop_id,
                operation: "upsert",
                version,
                snapshot,
            },
        )
        .await
    }
}

fn parse_uuid(value: &str) -> Result<Uuid, CommandError> {
    Uuid::parse_str(value).map_err(|_| CommandError::InvalidEntityId)
}

/// Returns the entity's current version, or `None` if it doesn't exist (or is
/// already deleted) for this owner.
async fn check_basket_version(
    transaction: &mut Transaction<'_, Postgres>,
    basket_id: Uuid,
    user_id: Uuid,
) -> Result<Option<i64>, sqlx::Error> {
    sqlx::query_scalar(
        "SELECT version FROM baskets WHERE id = $1 AND owner_id = $2 AND deleted_at IS NULL",
    )
    .bind(basket_id)
    .bind(user_id)
    .fetch_optional(&mut **transaction)
    .await
}

async fn check_shop_version(
    transaction: &mut Transaction<'_, Postgres>,
    shop_id: Uuid,
    user_id: Uuid,
) -> Result<Option<i64>, sqlx::Error> {
    sqlx::query_scalar(
        "SELECT version FROM shops WHERE id = $1 AND owner_id = $2 AND deleted_at IS NULL",
    )
    .bind(shop_id)
    .bind(user_id)
    .fetch_optional(&mut **transaction)
    .await
}

async fn increment_basket_version(
    transaction: &mut Transaction<'_, Postgres>,
    basket_id: Uuid,
    user_id: Uuid,
) -> Result<i64, sqlx::Error> {
    sqlx::query_scalar(
        "UPDATE baskets SET version = version + 1, updated_at = NOW() \
         WHERE id = $1 AND owner_id = $2 AND deleted_at IS NULL RETURNING version",
    )
    .bind(basket_id)
    .bind(user_id)
    .fetch_one(&mut **transaction)
    .await
}

async fn increment_shop_version(
    transaction: &mut Transaction<'_, Postgres>,
    shop_id: Uuid,
    user_id: Uuid,
) -> Result<i64, sqlx::Error> {
    sqlx::query_scalar(
        "UPDATE shops SET version = version + 1, updated_at = NOW() \
         WHERE id = $1 AND owner_id = $2 AND deleted_at IS NULL RETURNING version",
    )
    .bind(shop_id)
    .bind(user_id)
    .fetch_one(&mut **transaction)
    .await
}

async fn shop_snapshot(
    transaction: &mut Transaction<'_, Postgres>,
    shop_id: Uuid,
) -> Result<Value, sqlx::Error> {
    let (name, version): (String, i64) =
        sqlx::query_as("SELECT name, version FROM shops WHERE id = $1")
            .bind(shop_id)
            .fetch_one(&mut **transaction)
            .await?;
    let ordered_item_ids: Vec<Uuid> = sqlx::query_scalar(
        "SELECT item_id FROM shop_item_order WHERE shop_id = $1 ORDER BY position",
    )
    .bind(shop_id)
    .fetch_all(&mut **transaction)
    .await?;
    Ok(json!({
        "id": shop_id,
        "name": name,
        "version": version,
        "ordered_canonical_item_ids": ordered_item_ids,
    }))
}

async fn basket_snapshot(
    transaction: &mut Transaction<'_, Postgres>,
    basket_id: Uuid,
) -> Result<Value, sqlx::Error> {
    let (name, version): (String, i64) =
        sqlx::query_as("SELECT name, version FROM baskets WHERE id = $1")
            .bind(basket_id)
            .fetch_one(&mut **transaction)
            .await?;
    let items: Vec<(Uuid, Uuid, String)> = sqlx::query_as(
        "SELECT id, item_id, display_name FROM basket_items \
         WHERE basket_id = $1 AND removed_at IS NULL ORDER BY added_at, id",
    )
    .bind(basket_id)
    .fetch_all(&mut **transaction)
    .await?;
    Ok(json!({
        "id": basket_id,
        "name": name,
        "version": version,
        "items": items.into_iter().map(|(id, item_id, name)| json!({
            "id": id,
            "canonical_item_id": item_id,
            "name": name,
        })).collect::<Vec<_>>(),
    }))
}

fn basket_snapshot_from_json(entity_id: Uuid, value: Value) -> BasketSnapshot {
    BasketSnapshot {
        id: entity_id.to_string(),
        name: value["name"].as_str().unwrap_or_default().to_string(),
        version: value["version"].as_i64().unwrap_or_default(),
        items: value["items"]
            .as_array()
            .cloned()
            .unwrap_or_default()
            .into_iter()
            .map(|item| BasketItemSnapshot {
                id: item["id"].as_str().unwrap_or_default().to_string(),
                canonical_item_id: item["canonical_item_id"]
                    .as_str()
                    .unwrap_or_default()
                    .to_string(),
                name: item["name"].as_str().unwrap_or_default().to_string(),
            })
            .collect(),
    }
}

fn shop_snapshot_from_json(entity_id: Uuid, value: Value) -> ShopSnapshot {
    ShopSnapshot {
        id: entity_id.to_string(),
        name: value["name"].as_str().unwrap_or_default().to_string(),
        version: value["version"].as_i64().unwrap_or_default(),
        ordered_canonical_item_ids: value["ordered_canonical_item_ids"]
            .as_array()
            .map(|items| {
                items
                    .iter()
                    .filter_map(|item| item.as_str().map(|s| s.to_string()))
                    .collect()
            })
            .unwrap_or_default(),
    }
}

fn accepted(command_id: String) -> CommandResult {
    CommandResult {
        command_id,
        status: 1,
        rejection_code: String::new(),
        rejection_message: String::new(),
    }
}

fn rejected(command_id: String, code: &str, message: &str) -> CommandResult {
    CommandResult {
        command_id,
        status: 2,
        rejection_code: code.to_string(),
        rejection_message: message.to_string(),
    }
}

/// The client's expected_version/expected_basket_version didn't match the
/// server's current version — another device changed this entity first.
fn version_conflict(command_id: String, current_version: i64) -> CommandResult {
    rejected(
        command_id,
        "version_conflict",
        &format!("Entity was modified concurrently; current version is {current_version}"),
    )
}

fn result_json(result: &CommandResult) -> Value {
    json!({
        "status": result.status,
        "rejection_code": result.rejection_code,
        "rejection_message": result.rejection_message,
    })
}

fn result_from_json(command_id: String, value: Value) -> CommandResult {
    CommandResult {
        command_id,
        status: value["status"].as_i64().unwrap_or(2) as i32,
        rejection_code: value["rejection_code"]
            .as_str()
            .unwrap_or_default()
            .to_string(),
        rejection_message: value["rejection_message"]
            .as_str()
            .unwrap_or_default()
            .to_string(),
    }
}
