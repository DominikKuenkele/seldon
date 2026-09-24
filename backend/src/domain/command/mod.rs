use std::{
    collections::HashSet,
    sync::Arc,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use uuid::Uuid;

pub use self::repository::*;
use crate::{
    domain::{
        error::StorageError,
        graph,
        notification::{ChangeNotifier, ChangeSubscription},
    },
    entities::{
        basket::BasketSnapshot,
        command::{Command, CommandOutcome, RejectionCode},
        membership::SharedEntity,
        shop::ShopSnapshot,
        sync::{ChangedEntity, ChangesPage},
    },
    libs::text::canonical_name,
};

mod repository;

const MAX_PULL_LIMIT: u32 = 500;

/// Two consumptions by the same shopper further apart than this aren't
/// linked by a transition edge: they're treated as separate shopping trips,
/// so e.g. last week's final item doesn't link to this week's first one.
const EDGE_WINDOW: Duration = Duration::from_secs(45 * 60);

pub struct Handler {
    repository: Arc<dyn CommandRepository>,
    notifier: Arc<dyn ChangeNotifier>,
}

impl Handler {
    pub fn new(repository: Arc<dyn CommandRepository>, notifier: Arc<dyn ChangeNotifier>) -> Self {
        Self {
            repository,
            notifier,
        }
    }

    /// Applies a command at most once per `command_id`: a replayed id
    /// returns the stored outcome of the first attempt without re-applying
    /// anything. Once an accepted command has committed, every member of the
    /// touched entities is notified to pull.
    pub async fn execute(
        &self,
        user_id: Uuid,
        command_id: Uuid,
        command: &Command,
    ) -> Result<CommandOutcome, StorageError> {
        let mut unit = self.repository.begin().await?;

        if !unit.processed_commands().claim(user_id, command_id).await? {
            let stored = unit
                .processed_commands()
                .outcome(user_id, command_id)
                .await?;
            unit.commit().await?;
            return Ok(stored);
        }

        let mut recipients = HashSet::new();
        let outcome = apply(unit.as_mut(), user_id, command_id, command, &mut recipients).await?;
        unit.processed_commands()
            .record_outcome(user_id, command_id, &outcome)
            .await?;
        unit.commit().await?;

        // Only after commit, so a rolled-back command never triggers a pull.
        if outcome == CommandOutcome::Accepted {
            for recipient in recipients {
                self.notifier.publish(recipient);
            }
        }
        Ok(outcome)
    }

    /// Fires whenever an accepted command touching an entity this user is a
    /// member of commits.
    pub fn subscribe_changes(&self, user_id: Uuid) -> Box<dyn ChangeSubscription> {
        self.notifier.subscribe(user_id)
    }

    pub async fn pull_changes(
        &self,
        user_id: Uuid,
        after_cursor: i64,
        limit: u32,
    ) -> Result<ChangesPage, StorageError> {
        let limit = limit.clamp(1, MAX_PULL_LIMIT) as usize;
        let mut changes = self
            .repository
            .changes_after(user_id, after_cursor, limit as i64 + 1)
            .await?;

        let has_more = changes.len() > limit;
        changes.truncate(limit);
        let next_cursor = changes
            .last()
            .map(|change| change.cursor)
            .unwrap_or(after_cursor);
        Ok(ChangesPage {
            changes,
            next_cursor,
            has_more,
        })
    }
}

/// `recipients` collects every user whose change log was appended to.
async fn apply(
    unit: &mut dyn CommandUnitOfWork,
    user_id: Uuid,
    command_id: Uuid,
    command: &Command,
    recipients: &mut HashSet<Uuid>,
) -> Result<CommandOutcome, StorageError> {
    match command {
        Command::CreateBasket { basket_id, name } => {
            let name = name.trim();
            unit.baskets().insert(*basket_id, name).await?;
            unit.members()
                .add(SharedEntity::Basket(*basket_id), user_id)
                .await?;
            let snapshot = BasketSnapshot {
                id: *basket_id,
                name: name.to_string(),
                version: 1,
                items: vec![],
                member_count: 1,
            };
            append_for_members(unit, command_id, &basket_upsert(snapshot), recipients).await?;
        }
        Command::DeleteBasket {
            basket_id,
            expected_version,
        } => {
            let current = unit.baskets().version(*basket_id, user_id).await?;
            if let Some(rejection) = check_version(current, *expected_version, basket_not_found) {
                return Ok(rejection);
            }
            // Deleted for everyone; members stay attached so each gets the
            // delete.
            let version = unit.baskets().soft_delete(*basket_id, user_id).await?;
            let deleted = ChangedEntity::Basket {
                id: *basket_id,
                version,
                snapshot: None,
            };
            append_for_members(unit, command_id, &deleted, recipients).await?;
        }
        Command::CreateShop { shop_id, name } => {
            let name = name.trim();
            unit.shops().insert(*shop_id, name).await?;
            unit.members()
                .add(SharedEntity::Shop(*shop_id), user_id)
                .await?;
            let snapshot = ShopSnapshot {
                id: *shop_id,
                name: name.to_string(),
                version: 1,
                ordered_item_ids: vec![],
                member_count: 1,
            };
            append_for_members(unit, command_id, &shop_upsert(snapshot), recipients).await?;
        }
        Command::DeleteShop {
            shop_id,
            expected_version,
        } => {
            let current = unit.shops().version(*shop_id, user_id).await?;
            if let Some(rejection) = check_version(current, *expected_version, shop_not_found) {
                return Ok(rejection);
            }
            let version = unit.shops().soft_delete(*shop_id, user_id).await?;
            let deleted = ChangedEntity::Shop {
                id: *shop_id,
                version,
                snapshot: None,
            };
            append_for_members(unit, command_id, &deleted, recipients).await?;
        }
        Command::AddBasketItem {
            basket_id,
            basket_item_id,
            item_name,
            expected_basket_version,
        } => {
            let display_name = item_name.trim();
            if display_name.is_empty() {
                return Ok(CommandOutcome::rejected(
                    RejectionCode::InvalidItemName,
                    "Item name cannot be empty",
                ));
            }
            let current = unit.baskets().version(*basket_id, user_id).await?;
            if let Some(rejection) =
                check_version(current, *expected_basket_version, basket_not_found)
            {
                return Ok(rejection);
            }

            let item_id = unit
                .catalog()
                .upsert(&canonical_name(display_name), display_name)
                .await?;

            // Re-adding a previously removed/consumed item should revive its
            // existing row rather than piling up a fresh duplicate row for
            // the same item. The row adopts the client's freshly-generated
            // basket_item_id so the client and server always agree on the id
            // of the item it just optimistically added, instead of the
            // client only discovering a server-assigned id via a later full
            // pull. It also re-sorts to the end like a genuine fresh add
            // instead of resurrecting its original position.
            let applied = unit
                .basket_items()
                .reactivate(user_id, *basket_id, *basket_item_id, item_id, display_name)
                .await?
                || unit
                    .basket_items()
                    .insert(user_id, *basket_id, *basket_item_id, item_id, display_name)
                    .await?;
            if !applied {
                return Ok(CommandOutcome::rejected(
                    RejectionCode::ItemAlreadyInBasket,
                    "This item is already in the basket",
                ));
            }
            append_basket_upsert(unit, user_id, command_id, *basket_id, recipients).await?;
        }
        Command::RemoveBasketItem {
            basket_id,
            basket_item_id,
            expected_basket_version,
        } => {
            let current = unit.baskets().version(*basket_id, user_id).await?;
            if let Some(rejection) =
                check_version(current, *expected_basket_version, basket_not_found)
            {
                return Ok(rejection);
            }
            if !unit
                .basket_items()
                .remove(user_id, *basket_id, *basket_item_id)
                .await?
            {
                return Ok(basket_item_not_found());
            }
            append_basket_upsert(unit, user_id, command_id, *basket_id, recipients).await?;
        }
        Command::ConsumeBasketItem {
            basket_id,
            basket_item_id,
            shop_id,
            expected_basket_version,
            consumed_at_ms,
        } => {
            if unit.shops().version(*shop_id, user_id).await?.is_none() {
                return Ok(shop_not_found());
            }
            let current = unit.baskets().version(*basket_id, user_id).await?;
            if let Some(rejection) =
                check_version(current, *expected_basket_version, basket_not_found)
            {
                return Ok(rejection);
            }
            let Some(item_id) = unit
                .basket_items()
                .consume(user_id, *basket_id, *basket_item_id)
                .await?
            else {
                return Ok(basket_item_not_found());
            };
            let consumed_at_ms = consumed_at_or_now(*consumed_at_ms);
            // The previous item in this shopper's own chain: same user, same
            // basket, same shop, recent enough. Per user so two members
            // splitting up the store each record their own correct path
            // instead of interleaving into nonsense edges. Looked up before
            // recording this consumption so it doesn't see itself.
            let previous_item_id = unit
                .ordering()
                .last_consumption(*basket_id, *shop_id, user_id)
                .await?
                .filter(|previous| {
                    previous.consumed_at_ms.abs_diff(consumed_at_ms)
                        <= EDGE_WINDOW.as_millis() as u64
                })
                .map(|previous| previous.item_id);
            unit.ordering()
                .record_consumption(
                    user_id,
                    *basket_id,
                    *basket_item_id,
                    *shop_id,
                    consumed_at_ms,
                )
                .await?;
            append_basket_upsert(unit, user_id, command_id, *basket_id, recipients).await?;

            if let Some(previous_item_id) = previous_item_id
                && previous_item_id != item_id
            {
                unit.ordering()
                    .increment_transition(*shop_id, previous_item_id, item_id)
                    .await?;
            }

            resolve_shop_order(unit, user_id, command_id, *shop_id, item_id, recipients).await?;
        }
    }
    Ok(CommandOutcome::Accepted)
}

/// Re-solves a shop's learned item order after a consumption changes its
/// transition graph and appends the resulting shop snapshot as a change like
/// any other mutation. That snapshot is the only place the order is stored:
/// it's what clients receive, so there's no separate copy to keep in sync.
async fn resolve_shop_order(
    unit: &mut dyn CommandUnitOfWork,
    user_id: Uuid,
    command_id: Uuid,
    shop_id: Uuid,
    current_item_id: Uuid,
    recipients: &mut HashSet<Uuid>,
) -> Result<(), StorageError> {
    let edges = unit.ordering().transitions(shop_id).await?;

    // The node set is every item that has ever appeared in this shop's
    // transitions, plus the item just consumed — that union is what lets a
    // shop's very first-ever consumption (no edge yet) still get a position,
    // which the adjacency map's keys alone would miss.
    let mut nodes: HashSet<Uuid> = edges
        .iter()
        .flat_map(|edge| [edge.from_item_id, edge.to_item_id])
        .collect();
    nodes.insert(current_item_id);
    // Sorted for determinism: HashSet's iteration order depends on the
    // process's randomly-seeded hasher, which would otherwise make the
    // starting vector fed into graph::solve's fixed-seed shuffles (and
    // therefore the resolved order) vary across server restarts even with
    // byte-identical transition data.
    let mut nodes: Vec<Uuid> = nodes.into_iter().collect();
    nodes.sort();

    let ordered_item_ids = graph::solve(&graph::adjacency(&edges), &nodes);

    let version = unit.shops().increment_version(shop_id, user_id).await?;
    let member_count = unit.members().ids(SharedEntity::Shop(shop_id)).await?.len() as i32;
    let snapshot = ShopSnapshot {
        id: shop_id,
        name: unit.shops().name(shop_id).await?,
        version,
        ordered_item_ids,
        member_count,
    };
    append_for_members(unit, command_id, &shop_upsert(snapshot), recipients).await
}

async fn append_basket_upsert(
    unit: &mut dyn CommandUnitOfWork,
    user_id: Uuid,
    command_id: Uuid,
    basket_id: Uuid,
    recipients: &mut HashSet<Uuid>,
) -> Result<(), StorageError> {
    unit.baskets().increment_version(basket_id, user_id).await?;
    let snapshot = unit.baskets().snapshot(basket_id).await?;
    append_for_members(unit, command_id, &basket_upsert(snapshot), recipients).await
}

/// Appends a change to the log of every member of the changed entity, so all
/// of them pull it, and records them for notification after commit.
pub(crate) async fn append_for_members(
    unit: &mut dyn CommandUnitOfWork,
    command_id: Uuid,
    change: &ChangedEntity,
    recipients: &mut HashSet<Uuid>,
) -> Result<(), StorageError> {
    let entity = match change {
        ChangedEntity::Basket { id, .. } => SharedEntity::Basket(*id),
        ChangedEntity::Shop { id, .. } => SharedEntity::Shop(*id),
    };
    let members = unit.members().ids(entity).await?;
    unit.change_log()
        .append(&members, command_id, change)
        .await?;
    recipients.extend(members);
    Ok(())
}

/// The client's consumption time, or now if it's missing or in the future
/// (a device clock can be off; the future would also break the edge window).
fn consumed_at_or_now(consumed_at_ms: i64) -> i64 {
    let now_ms = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|elapsed| elapsed.as_millis() as i64)
        .unwrap_or_default();
    if consumed_at_ms <= 0 || consumed_at_ms > now_ms {
        now_ms
    } else {
        consumed_at_ms
    }
}

pub(crate) fn basket_upsert(snapshot: BasketSnapshot) -> ChangedEntity {
    ChangedEntity::Basket {
        id: snapshot.id,
        version: snapshot.version,
        snapshot: Some(snapshot),
    }
}

pub(crate) fn shop_upsert(snapshot: ShopSnapshot) -> ChangedEntity {
    ChangedEntity::Shop {
        id: snapshot.id,
        version: snapshot.version,
        snapshot: Some(snapshot),
    }
}

/// The rejection to return, if any: `not_found` when the entity doesn't
/// exist, a version conflict when the client's expected version doesn't
/// match the current one (another device changed it first).
fn check_version(
    current: Option<i64>,
    expected: i64,
    not_found: fn() -> CommandOutcome,
) -> Option<CommandOutcome> {
    match current {
        None => Some(not_found()),
        Some(current) if current != expected => Some(CommandOutcome::rejected(
            RejectionCode::VersionConflict,
            format!("Entity was modified concurrently; current version is {current}"),
        )),
        Some(_) => None,
    }
}

fn basket_not_found() -> CommandOutcome {
    CommandOutcome::rejected(RejectionCode::BasketNotFound, "Basket does not exist")
}

fn shop_not_found() -> CommandOutcome {
    CommandOutcome::rejected(RejectionCode::ShopNotFound, "Shop does not exist")
}

fn basket_item_not_found() -> CommandOutcome {
    CommandOutcome::rejected(
        RejectionCode::BasketItemNotFound,
        "Basket item does not exist or was already removed",
    )
}
