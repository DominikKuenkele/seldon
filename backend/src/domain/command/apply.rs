use std::{collections::HashSet, time::Instant};

use uuid::Uuid;

use super::{CommandUnitOfWork, MAX_AMOUNT_LENGTH, MAX_NAME_LENGTH};
use crate::{
    domain::{
        error::StorageError,
        graph,
        telemetry::{SOLVE_CONSUMPTIONS, SOLVE_DURATION, SOLVE_ITEMS},
    },
    entities::{
        basket::BasketSnapshot,
        command::{Command, CommandOutcome, RejectionCode},
        membership::SharedEntity,
        shop::{ShopLocation, ShopSnapshot},
        sync::ChangedEntity,
    },
    libs::{text::canonical_name, time::now_ms},
};

pub(super) async fn apply(
    unit: &mut dyn CommandUnitOfWork,
    user_id: Uuid,
    command_id: Uuid,
    command: &Command,
    recipients: &mut HashSet<Uuid>,
    decay_rate: f64,
) -> Result<CommandOutcome, StorageError> {
    let mut applying = Applying {
        unit,
        user_id,
        command_id,
        recipients,
        decay_rate,
    };
    match command {
        Command::CreateBasket { basket_id, name } => applying.create_basket(*basket_id, name).await,
        Command::DeleteBasket {
            basket_id,
            expected_version,
        } => applying.delete_basket(*basket_id, *expected_version).await,
        Command::RenameBasket {
            basket_id,
            name,
            expected_version,
        } => {
            applying
                .rename_basket(*basket_id, name, *expected_version)
                .await
        }
        Command::CreateShop { shop_id, name } => applying.create_shop(*shop_id, name).await,
        Command::DeleteShop {
            shop_id,
            expected_version,
        } => applying.delete_shop(*shop_id, *expected_version).await,
        Command::RenameShop {
            shop_id,
            name,
            expected_version,
        } => {
            applying
                .rename_shop(*shop_id, name, *expected_version)
                .await
        }
        Command::SetShopLocation {
            shop_id,
            location,
            expected_version,
        } => {
            applying
                .set_shop_location(*shop_id, *location, *expected_version)
                .await
        }
        Command::AddBasketItem {
            basket_id,
            basket_item_id,
            item_name,
            amount,
            expected_basket_version,
        } => {
            applying
                .add_basket_item(
                    *basket_id,
                    *basket_item_id,
                    item_name,
                    amount,
                    *expected_basket_version,
                )
                .await
        }
        Command::SetBasketItemAmount {
            basket_id,
            basket_item_id,
            amount,
            expected_basket_version,
        } => {
            applying
                .set_basket_item_amount(
                    *basket_id,
                    *basket_item_id,
                    amount,
                    *expected_basket_version,
                )
                .await
        }
        Command::RemoveBasketItem {
            basket_id,
            basket_item_id,
            expected_basket_version,
        } => {
            applying
                .remove_basket_item(*basket_id, *basket_item_id, *expected_basket_version)
                .await
        }
        Command::MoveBasketItem {
            source_basket_id,
            basket_item_id,
            expected_source_version,
            target_basket_id,
            target_basket_item_id,
            expected_target_version,
        } => {
            applying
                .move_basket_item(
                    (*source_basket_id, *expected_source_version),
                    *basket_item_id,
                    (*target_basket_id, *expected_target_version),
                    *target_basket_item_id,
                )
                .await
        }
        Command::ConsumeBasketItem {
            basket_id,
            basket_item_id,
            shop_id,
            expected_basket_version,
            consumed_at_ms,
        } => {
            applying
                .consume_basket_item(
                    *basket_id,
                    *basket_item_id,
                    *shop_id,
                    *expected_basket_version,
                    *consumed_at_ms,
                )
                .await
        }
    }
}

struct Applying<'a> {
    unit: &'a mut dyn CommandUnitOfWork,
    user_id: Uuid,
    command_id: Uuid,
    recipients: &'a mut HashSet<Uuid>,
    decay_rate: f64,
}

type Applied = Result<CommandOutcome, StorageError>;

impl Applying<'_> {
    async fn create_basket(&mut self, basket_id: Uuid, name: &str) -> Applied {
        let Some(name) = valid_name(name) else {
            return Ok(invalid_name());
        };
        if self.unit.baskets().id_taken(basket_id).await? {
            return Ok(id_conflict());
        }
        self.unit.baskets().insert(basket_id, name).await?;
        self.unit
            .members()
            .add(SharedEntity::Basket(basket_id), self.user_id)
            .await?;
        let snapshot = BasketSnapshot {
            id: basket_id,
            name: name.to_string(),
            version: 1,
            items: vec![],
            member_count: 1,
        };
        self.append(&basket_upsert(snapshot)).await
    }

    async fn delete_basket(&mut self, basket_id: Uuid, expected_version: i64) -> Applied {
        if let Some(rejection) = self.check_basket(basket_id, expected_version).await? {
            return Ok(rejection);
        }
        // Members stay attached so each of them receives the delete.
        let version = self
            .unit
            .baskets()
            .soft_delete(basket_id, self.user_id)
            .await?;
        self.append(&ChangedEntity::Basket {
            id: basket_id,
            version,
            snapshot: None,
            moved_out: Vec::new(),
        })
        .await
    }

    async fn rename_basket(
        &mut self,
        basket_id: Uuid,
        name: &str,
        expected_version: i64,
    ) -> Applied {
        let Some(name) = valid_name(name) else {
            return Ok(invalid_name());
        };
        if let Some(rejection) = self.check_basket(basket_id, expected_version).await? {
            return Ok(rejection);
        }
        self.unit
            .baskets()
            .rename(basket_id, self.user_id, name)
            .await?;
        self.append_basket_upsert(basket_id).await
    }

    async fn create_shop(&mut self, shop_id: Uuid, name: &str) -> Applied {
        let Some(name) = valid_name(name) else {
            return Ok(invalid_name());
        };
        if self.unit.shops().id_taken(shop_id).await? {
            return Ok(id_conflict());
        }
        self.unit.shops().insert(shop_id, name).await?;
        self.unit
            .members()
            .add(SharedEntity::Shop(shop_id), self.user_id)
            .await?;
        let snapshot = ShopSnapshot {
            id: shop_id,
            name: name.to_string(),
            version: 1,
            ordered_item_ids: vec![],
            member_count: 1,
            location: None,
        };
        self.append(&shop_upsert(snapshot)).await
    }

    async fn delete_shop(&mut self, shop_id: Uuid, expected_version: i64) -> Applied {
        let current = self.unit.shops().version(shop_id, self.user_id).await?;
        if let Some(rejection) = check_version(current, expected_version, shop_not_found) {
            return Ok(rejection);
        }
        let version = self.unit.shops().soft_delete(shop_id, self.user_id).await?;
        self.append(&ChangedEntity::Shop {
            id: shop_id,
            version,
            snapshot: None,
        })
        .await
    }

    async fn rename_shop(&mut self, shop_id: Uuid, name: &str, expected_version: i64) -> Applied {
        let Some(name) = valid_name(name) else {
            return Ok(invalid_name());
        };
        let current = self.unit.shops().version(shop_id, self.user_id).await?;
        if let Some(rejection) = check_version(current, expected_version, shop_not_found) {
            return Ok(rejection);
        }
        let shops = self.unit.shops();
        shops.rename(shop_id, self.user_id, name).await?;
        shops.increment_version(shop_id, self.user_id).await?;
        let current = shops.current_state(shop_id).await?;
        self.append(&current).await
    }

    async fn set_shop_location(
        &mut self,
        shop_id: Uuid,
        location: Option<ShopLocation>,
        expected_version: i64,
    ) -> Applied {
        let current = self.unit.shops().version(shop_id, self.user_id).await?;
        if let Some(rejection) = check_version(current, expected_version, shop_not_found) {
            return Ok(rejection);
        }
        let shops = self.unit.shops();
        shops.set_location(shop_id, self.user_id, location).await?;
        shops.increment_version(shop_id, self.user_id).await?;
        let current = shops.current_state(shop_id).await?;
        self.append(&current).await
    }

    async fn add_basket_item(
        &mut self,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_name: &str,
        amount: &str,
        expected_basket_version: i64,
    ) -> Applied {
        let Some(display_name) = valid_name(item_name) else {
            return Ok(CommandOutcome::rejected(
                RejectionCode::InvalidItemName,
                format!("Item name must have 1 to {MAX_NAME_LENGTH} characters"),
            ));
        };
        let Some(amount) = valid_amount(amount) else {
            return Ok(invalid_amount());
        };
        if let Some(rejection) = self
            .check_basket(basket_id, expected_basket_version)
            .await?
        {
            return Ok(rejection);
        }
        if self.unit.basket_items().id_taken(basket_item_id).await? {
            return Ok(id_conflict());
        }
        let item_id = self
            .unit
            .catalog()
            .upsert(&canonical_name(display_name), display_name)
            .await?;

        // Reviving the old row keeps its consumption history on one row; it adopts the
        // client's new id so client and server agree on it without a round trip.
        let items = self.unit.basket_items();
        let applied = items
            .reactivate(
                self.user_id,
                basket_id,
                basket_item_id,
                item_id,
                display_name,
                amount,
            )
            .await?
            || items
                .insert(
                    self.user_id,
                    basket_id,
                    basket_item_id,
                    item_id,
                    display_name,
                    amount,
                )
                .await?;
        if !applied {
            return Ok(CommandOutcome::rejected(
                RejectionCode::ItemAlreadyInBasket,
                "This item is already in the basket",
            ));
        }
        self.append_basket_upsert(basket_id).await
    }

    async fn set_basket_item_amount(
        &mut self,
        basket_id: Uuid,
        basket_item_id: Uuid,
        amount: &str,
        expected_basket_version: i64,
    ) -> Applied {
        let Some(amount) = valid_amount(amount) else {
            return Ok(invalid_amount());
        };
        if let Some(rejection) = self
            .check_basket(basket_id, expected_basket_version)
            .await?
        {
            return Ok(rejection);
        }
        if !self
            .unit
            .basket_items()
            .set_amount(self.user_id, basket_id, basket_item_id, amount)
            .await?
        {
            return Ok(basket_item_not_found());
        }
        self.append_basket_upsert(basket_id).await
    }

    async fn remove_basket_item(
        &mut self,
        basket_id: Uuid,
        basket_item_id: Uuid,
        expected_basket_version: i64,
    ) -> Applied {
        if let Some(rejection) = self
            .check_basket(basket_id, expected_basket_version)
            .await?
        {
            return Ok(rejection);
        }
        if !self
            .unit
            .basket_items()
            .remove(self.user_id, basket_id, basket_item_id)
            .await?
        {
            return Ok(basket_item_not_found());
        }
        self.append_basket_upsert(basket_id).await
    }

    async fn move_basket_item(
        &mut self,
        (source_basket_id, expected_source_version): (Uuid, i64),
        basket_item_id: Uuid,
        (target_basket_id, expected_target_version): (Uuid, i64),
        target_basket_item_id: Uuid,
    ) -> Applied {
        if let Some(rejection) = self
            .check_basket(source_basket_id, expected_source_version)
            .await?
        {
            return Ok(rejection);
        }
        if let Some(rejection) = self
            .check_basket(target_basket_id, expected_target_version)
            .await?
        {
            return Ok(rejection);
        }
        if self
            .unit
            .basket_items()
            .id_taken(target_basket_item_id)
            .await?
        {
            return Ok(id_conflict());
        }
        let items = self.unit.basket_items();
        let Some(moved) = items.active(source_basket_id, basket_item_id).await? else {
            return Ok(basket_item_not_found());
        };
        items
            .remove(self.user_id, source_basket_id, basket_item_id)
            .await?;
        match items
            .active_for_item(target_basket_id, moved.canonical_item_id)
            .await?
        {
            Some(existing) => {
                if !moved.amount.is_empty() {
                    items
                        .set_amount(self.user_id, target_basket_id, existing.id, &moved.amount)
                        .await?;
                }
            }
            None => {
                let reactivated = items
                    .reactivate(
                        self.user_id,
                        target_basket_id,
                        target_basket_item_id,
                        moved.canonical_item_id,
                        &moved.name,
                        &moved.amount,
                    )
                    .await?;
                if !reactivated {
                    items
                        .insert(
                            self.user_id,
                            target_basket_id,
                            target_basket_item_id,
                            moved.canonical_item_id,
                            &moved.name,
                            &moved.amount,
                        )
                        .await?;
                }
            }
        }

        self.unit
            .baskets()
            .increment_version(source_basket_id, self.user_id)
            .await?;
        let mut source = self.unit.baskets().current_state(source_basket_id).await?;
        if let ChangedEntity::Basket { moved_out, .. } = &mut source {
            moved_out.push(basket_item_id);
        }
        self.append(&source).await?;
        self.append_basket_upsert(target_basket_id).await
    }

    async fn consume_basket_item(
        &mut self,
        basket_id: Uuid,
        basket_item_id: Uuid,
        shop_id: Uuid,
        expected_basket_version: i64,
        consumed_at_ms: i64,
    ) -> Applied {
        if self
            .unit
            .shops()
            .version(shop_id, self.user_id)
            .await?
            .is_none()
        {
            return Ok(shop_not_found());
        }
        if let Some(rejection) = self
            .check_basket(basket_id, expected_basket_version)
            .await?
        {
            return Ok(rejection);
        }
        if self
            .unit
            .basket_items()
            .consume(self.user_id, basket_id, basket_item_id)
            .await?
            .is_none()
        {
            return Ok(basket_item_not_found());
        }
        self.unit
            .ordering()
            .record_consumption(
                self.user_id,
                basket_id,
                basket_item_id,
                shop_id,
                consumed_at_or_now(consumed_at_ms),
            )
            .await?;
        self.append_basket_upsert(basket_id).await?;
        resolve_shop_order(
            self.unit,
            self.user_id,
            self.command_id,
            shop_id,
            self.recipients,
            self.decay_rate,
        )
        .await?;
        Ok(CommandOutcome::Accepted)
    }

    async fn check_basket(
        &mut self,
        basket_id: Uuid,
        expected_version: i64,
    ) -> Result<Option<CommandOutcome>, StorageError> {
        let current = self.unit.baskets().version(basket_id, self.user_id).await?;
        Ok(check_version(current, expected_version, basket_not_found))
    }

    async fn append(&mut self, change: &ChangedEntity) -> Applied {
        append_for_members(self.unit, self.command_id, change, self.recipients).await?;
        Ok(CommandOutcome::Accepted)
    }

    async fn append_basket_upsert(&mut self, basket_id: Uuid) -> Applied {
        append_basket_upsert(
            self.unit,
            self.user_id,
            self.command_id,
            basket_id,
            self.recipients,
        )
        .await?;
        Ok(CommandOutcome::Accepted)
    }
}

async fn resolve_shop_order(
    unit: &mut dyn CommandUnitOfWork,
    user_id: Uuid,
    command_id: Uuid,
    shop_id: Uuid,
    recipients: &mut HashSet<Uuid>,
    decay_rate: f64,
) -> Result<(), StorageError> {
    let consumptions = unit
        .ordering()
        .shop_consumptions(shop_id, graph::MAX_CONSUMPTIONS)
        .await?;
    SOLVE_CONSUMPTIONS.record(consumptions.len() as u64, &[]);
    let span = tracing::info_span!(
        "solve_shop_order",
        consumptions = consumptions.len(),
        items = tracing::field::Empty
    );
    // Off the async workers: a long solve would otherwise stall unrelated requests.
    let ordered_item_ids = tokio::task::spawn_blocking(move || {
        let _entered = span.enter();
        let started = Instant::now();
        let order = graph::learned_order(&consumptions, decay_rate);
        span.record("items", order.len());
        SOLVE_DURATION.record(started.elapsed().as_secs_f64(), &[]);
        SOLVE_ITEMS.record(order.len() as u64, &[]);
        order
    })
    .await?;

    let shop = unit.shops().increment_version(shop_id, user_id).await?;
    let member_count = i32::try_from(unit.members().ids(SharedEntity::Shop(shop_id)).await?.len())
        .unwrap_or(i32::MAX);
    let snapshot = ShopSnapshot {
        id: shop_id,
        name: shop.name,
        version: shop.version,
        ordered_item_ids,
        member_count,
        location: shop.location,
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
    let current = unit.baskets().current_state(basket_id).await?;
    append_for_members(unit, command_id, &current, recipients).await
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

fn valid_name(name: &str) -> Option<&str> {
    let name = name.trim();
    (1..=MAX_NAME_LENGTH)
        .contains(&name.chars().count())
        .then_some(name)
}

fn invalid_name() -> CommandOutcome {
    CommandOutcome::rejected(
        RejectionCode::InvalidName,
        format!("Name must have 1 to {MAX_NAME_LENGTH} characters"),
    )
}

fn valid_amount(amount: &str) -> Option<&str> {
    let amount = amount.trim();
    (amount.chars().count() <= MAX_AMOUNT_LENGTH).then_some(amount)
}

fn invalid_amount() -> CommandOutcome {
    CommandOutcome::rejected(
        RejectionCode::InvalidAmount,
        format!("Amount must have at most {MAX_AMOUNT_LENGTH} characters"),
    )
}

fn id_conflict() -> CommandOutcome {
    CommandOutcome::rejected(RejectionCode::IdConflict, "This id is already in use")
}

/// Device clocks can be off, and a future time would break trip splitting.
fn consumed_at_or_now(consumed_at_ms: i64) -> i64 {
    let now_ms = now_ms();
    if consumed_at_ms <= 0 || consumed_at_ms > now_ms {
        now_ms
    } else {
        consumed_at_ms
    }
}

fn basket_upsert(snapshot: BasketSnapshot) -> ChangedEntity {
    ChangedEntity::Basket {
        id: snapshot.id,
        version: snapshot.version,
        snapshot: Some(snapshot),
        moved_out: Vec::new(),
    }
}

fn shop_upsert(snapshot: ShopSnapshot) -> ChangedEntity {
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
