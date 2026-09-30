use std::{
    collections::HashSet,
    sync::Arc,
    time::{Instant, SystemTime, UNIX_EPOCH},
};

use opentelemetry::KeyValue;
use uuid::Uuid;

pub use self::repository::*;
use crate::{
    domain::{
        error::StorageError,
        graph,
        notification::{ChangeNotifier, ChangeSubscription, UserEvent},
        telemetry::{COMMAND_DURATION, PULL_DURATION, SOLVE_DURATION, SOLVE_ITEMS},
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
pub const MAX_NAME_LENGTH: usize = 200;

pub struct Handler {
    repository: Arc<dyn CommandRepository>,
    notifier: Arc<dyn ChangeNotifier>,
    decay_rate: f64,
}

impl Handler {
    pub fn new(
        repository: Arc<dyn CommandRepository>,
        notifier: Arc<dyn ChangeNotifier>,
        decay_rate: f64,
    ) -> Self {
        Self {
            repository,
            notifier,
            decay_rate,
        }
    }

    #[tracing::instrument(
        skip_all,
        fields(%user_id, command = command.name(), outcome = tracing::field::Empty)
    )]
    pub async fn execute(
        &self,
        user_id: Uuid,
        command_id: Uuid,
        command: &Command,
    ) -> Result<CommandOutcome, StorageError> {
        let started = Instant::now();
        let (outcome, label) = self.execute_once(user_id, command_id, command).await?;
        tracing::Span::current().record("outcome", label);
        if let CommandOutcome::Rejected { code, message } = &outcome
            && label != "replayed"
        {
            tracing::info!(code = code.as_str(), reason = message, "command rejected");
        }
        COMMAND_DURATION.record(
            started.elapsed().as_secs_f64(),
            &[
                KeyValue::new("command", command.name()),
                KeyValue::new("outcome", label),
            ],
        );
        Ok(outcome)
    }

    async fn execute_once(
        &self,
        user_id: Uuid,
        command_id: Uuid,
        command: &Command,
    ) -> Result<(CommandOutcome, &'static str), StorageError> {
        let mut unit = self.repository.begin().await?;

        if !unit.processed_commands().claim(user_id, command_id).await? {
            let stored = unit
                .processed_commands()
                .outcome(user_id, command_id)
                .await?;
            unit.commit().await?;
            return Ok((stored, "replayed"));
        }

        let mut recipients = HashSet::new();
        let outcome = apply(
            unit.as_mut(),
            user_id,
            command_id,
            command,
            &mut recipients,
            self.decay_rate,
        )
        .await?;
        unit.processed_commands()
            .record_outcome(user_id, command_id, &outcome)
            .await?;
        unit.commit().await?;

        // Only after commit, so rolled-back work never pokes clients.
        if outcome == CommandOutcome::Accepted {
            for recipient in recipients {
                self.notifier.publish(recipient, UserEvent::DataChanged);
            }
        }
        let label = match &outcome {
            CommandOutcome::Accepted => "accepted",
            CommandOutcome::Rejected { code, .. } => code.as_str(),
        };
        Ok((outcome, label))
    }

    pub fn subscribe_changes(&self, user_id: Uuid) -> Box<dyn ChangeSubscription> {
        self.notifier.subscribe(user_id)
    }

    #[tracing::instrument(skip_all, fields(%user_id, changes = tracing::field::Empty))]
    pub async fn pull_changes(
        &self,
        user_id: Uuid,
        after_cursor: i64,
        limit: u32,
    ) -> Result<ChangesPage, StorageError> {
        let started = Instant::now();
        let page = self.page_after(user_id, after_cursor, limit).await?;
        tracing::Span::current().record("changes", page.changes.len());
        PULL_DURATION.record(started.elapsed().as_secs_f64(), &[]);
        Ok(page)
    }

    async fn page_after(
        &self,
        user_id: Uuid,
        after_cursor: i64,
        limit: u32,
    ) -> Result<ChangesPage, StorageError> {
        let limit = limit.clamp(1, MAX_PULL_LIMIT);
        let mut changes = self
            .repository
            .changes_after(user_id, after_cursor, i64::from(limit) + 1)
            .await?;
        let limit = limit as usize;

        let has_more = changes.len() > limit;
        changes.truncate(limit);
        let next_cursor = changes.last().map_or(after_cursor, |change| change.cursor);
        Ok(ChangesPage {
            changes,
            next_cursor,
            has_more,
        })
    }
}

async fn apply(
    unit: &mut dyn CommandUnitOfWork,
    user_id: Uuid,
    command_id: Uuid,
    command: &Command,
    recipients: &mut HashSet<Uuid>,
    decay_rate: f64,
) -> Result<CommandOutcome, StorageError> {
    match command {
        Command::CreateBasket { basket_id, name } => {
            let name = name.trim();
            if !is_valid_name(name) {
                return Ok(invalid_name());
            }
            if unit.baskets().id_taken(*basket_id).await? {
                return Ok(id_conflict());
            }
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
            // Members stay attached so each of them receives the delete.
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
            if !is_valid_name(name) {
                return Ok(invalid_name());
            }
            if unit.shops().id_taken(*shop_id).await? {
                return Ok(id_conflict());
            }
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
            if !is_valid_name(display_name) {
                return Ok(CommandOutcome::rejected(
                    RejectionCode::InvalidItemName,
                    format!("Item name must have 1 to {MAX_NAME_LENGTH} characters"),
                ));
            }
            let current = unit.baskets().version(*basket_id, user_id).await?;
            if let Some(rejection) =
                check_version(current, *expected_basket_version, basket_not_found)
            {
                return Ok(rejection);
            }

            if unit.basket_items().id_taken(*basket_item_id).await? {
                return Ok(id_conflict());
            }
            let item_id = unit
                .catalog()
                .upsert(&canonical_name(display_name), display_name)
                .await?;

            // Reviving the old row keeps its consumption history on one row; it adopts the
            // client's new id so client and server agree on it without a round trip.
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
            if unit
                .basket_items()
                .consume(user_id, *basket_id, *basket_item_id)
                .await?
                .is_none()
            {
                return Ok(basket_item_not_found());
            }
            unit.ordering()
                .record_consumption(
                    user_id,
                    *basket_id,
                    *basket_item_id,
                    *shop_id,
                    consumed_at_or_now(*consumed_at_ms),
                )
                .await?;
            append_basket_upsert(unit, user_id, command_id, *basket_id, recipients).await?;
            resolve_shop_order(unit, user_id, command_id, *shop_id, recipients, decay_rate).await?;
        }
    }
    Ok(CommandOutcome::Accepted)
}

async fn resolve_shop_order(
    unit: &mut dyn CommandUnitOfWork,
    user_id: Uuid,
    command_id: Uuid,
    shop_id: Uuid,
    recipients: &mut HashSet<Uuid>,
    decay_rate: f64,
) -> Result<(), StorageError> {
    let consumptions = unit.ordering().shop_consumptions(shop_id).await?;
    let ordered_item_ids = {
        let _span = tracing::info_span!(
            "solve_shop_order",
            consumptions = consumptions.len(),
            items = tracing::field::Empty
        )
        .entered();
        let started = Instant::now();
        let order = graph::learned_order(&consumptions, decay_rate);
        tracing::Span::current().record("items", order.len());
        SOLVE_DURATION.record(started.elapsed().as_secs_f64(), &[]);
        SOLVE_ITEMS.record(order.len() as u64, &[]);
        order
    };

    let version = unit.shops().increment_version(shop_id, user_id).await?;
    let member_count = i32::try_from(unit.members().ids(SharedEntity::Shop(shop_id)).await?.len())
        .unwrap_or(i32::MAX);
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

fn is_valid_name(name: &str) -> bool {
    !name.is_empty() && name.chars().count() <= MAX_NAME_LENGTH
}

fn invalid_name() -> CommandOutcome {
    CommandOutcome::rejected(
        RejectionCode::InvalidName,
        format!("Name must have 1 to {MAX_NAME_LENGTH} characters"),
    )
}

fn id_conflict() -> CommandOutcome {
    CommandOutcome::rejected(RejectionCode::IdConflict, "This id is already in use")
}

/// Device clocks can be off, and a future time would break trip splitting.
fn consumed_at_or_now(consumed_at_ms: i64) -> i64 {
    let now_ms = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|elapsed| i64::try_from(elapsed.as_millis()).unwrap_or(i64::MAX))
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
