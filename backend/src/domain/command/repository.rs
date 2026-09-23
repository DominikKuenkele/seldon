//! Persistence ports for command handling. Every repository handed out by a
//! `CommandUnitOfWork` works inside that unit's single transaction.
//!
//! Basket/shop lookups and mutations only ever match non-deleted entities
//! owned by `owner_id`.

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::error::StorageError,
    entities::{
        basket::BasketSnapshot,
        command::CommandOutcome,
        ordering::TransitionEdge,
        shop::ShopSnapshot,
        sync::{Change, ChangedEntity},
    },
};

#[async_trait]
pub trait CommandRepository: Send + Sync {
    /// Opens a unit of work that holds a per-user lock until it commits or is
    /// dropped. This serializes all of one user's commands (across however
    /// many devices they run): without it, two concurrent commands can both
    /// read the same expected version before either commits and both get
    /// applied, and their change-log entries (cursor allocated at write
    /// time, not commit time) can commit out of order, permanently skipping
    /// one for a client that already advanced past the higher cursor. Scoped
    /// per user, not global, since pulls only ever order/filter within one
    /// user.
    async fn begin(&self, user_id: Uuid) -> Result<Box<dyn CommandUnitOfWork>, StorageError>;

    /// Up to `limit` change-log entries after `after_cursor`, in cursor order.
    async fn changes_after(
        &self,
        user_id: Uuid,
        after_cursor: i64,
        limit: i64,
    ) -> Result<Vec<Change>, StorageError>;
}

/// One command's transaction. Everything done through the repositories it
/// hands out is applied atomically on `commit`; dropping it without
/// committing discards everything.
#[async_trait]
pub trait CommandUnitOfWork: Send {
    fn processed_commands(&mut self) -> &mut dyn ProcessedCommands;
    fn baskets(&mut self) -> &mut dyn BasketRepository;
    fn basket_items(&mut self) -> &mut dyn BasketItemRepository;
    fn shops(&mut self) -> &mut dyn ShopRepository;
    fn catalog(&mut self) -> &mut dyn ItemCatalog;
    fn ordering(&mut self) -> &mut dyn OrderingRepository;
    fn change_log(&mut self) -> &mut dyn ChangeLog;

    async fn commit(self: Box<Self>) -> Result<(), StorageError>;
}

/// Idempotency record of every command id a user has sent.
#[async_trait]
pub trait ProcessedCommands: Send {
    /// Records `command_id` as being processed; `false` if it already was.
    async fn claim(&mut self, user_id: Uuid, command_id: Uuid) -> Result<bool, StorageError>;
    async fn outcome(
        &mut self,
        user_id: Uuid,
        command_id: Uuid,
    ) -> Result<CommandOutcome, StorageError>;
    async fn record_outcome(
        &mut self,
        user_id: Uuid,
        command_id: Uuid,
        outcome: &CommandOutcome,
    ) -> Result<(), StorageError>;
}

#[async_trait]
pub trait BasketRepository: Send {
    /// Current version, `None` if it doesn't exist.
    async fn version(
        &mut self,
        basket_id: Uuid,
        owner_id: Uuid,
    ) -> Result<Option<i64>, StorageError>;
    async fn insert(
        &mut self,
        basket_id: Uuid,
        owner_id: Uuid,
        name: &str,
    ) -> Result<(), StorageError>;
    /// Soft-deletes and bumps the version; returns the new version.
    async fn soft_delete(&mut self, basket_id: Uuid, owner_id: Uuid) -> Result<i64, StorageError>;
    async fn increment_version(
        &mut self,
        basket_id: Uuid,
        owner_id: Uuid,
    ) -> Result<i64, StorageError>;
    async fn snapshot(&mut self, basket_id: Uuid) -> Result<BasketSnapshot, StorageError>;
}

#[async_trait]
pub trait BasketItemRepository: Send {
    /// Revives a removed/consumed row for this item in the basket under the
    /// new `basket_item_id`, resetting `added_at`; `false` if there is none.
    async fn reactivate(
        &mut self,
        owner_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_id: Uuid,
        display_name: &str,
    ) -> Result<bool, StorageError>;
    /// `false` if the item is already active in the basket.
    async fn insert(
        &mut self,
        owner_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_id: Uuid,
        display_name: &str,
    ) -> Result<bool, StorageError>;
    /// Marks an active basket item removed; `false` if it isn't active.
    async fn remove(
        &mut self,
        owner_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<bool, StorageError>;
    /// Like `remove`, returning the catalog item id if removed.
    async fn consume(
        &mut self,
        owner_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<Option<Uuid>, StorageError>;
}

#[async_trait]
pub trait ShopRepository: Send {
    /// Current version, `None` if it doesn't exist.
    async fn version(&mut self, shop_id: Uuid, owner_id: Uuid)
    -> Result<Option<i64>, StorageError>;
    async fn insert(
        &mut self,
        shop_id: Uuid,
        owner_id: Uuid,
        name: &str,
    ) -> Result<(), StorageError>;
    /// Soft-deletes and bumps the version; returns the new version.
    async fn soft_delete(&mut self, shop_id: Uuid, owner_id: Uuid) -> Result<i64, StorageError>;
    async fn increment_version(
        &mut self,
        shop_id: Uuid,
        owner_id: Uuid,
    ) -> Result<i64, StorageError>;
    async fn snapshot(&mut self, shop_id: Uuid) -> Result<ShopSnapshot, StorageError>;
}

/// The global item catalog.
#[async_trait]
pub trait ItemCatalog: Send {
    /// The item with this canonical name, created if missing.
    async fn upsert(
        &mut self,
        canonical_name: &str,
        display_name: &str,
    ) -> Result<Uuid, StorageError>;
}

/// Consumption history and what's learned from it per shop.
#[async_trait]
pub trait OrderingRepository: Send {
    /// Catalog item of the most recent consumption in this basket.
    async fn last_consumed_item(&mut self, basket_id: Uuid) -> Result<Option<Uuid>, StorageError>;
    async fn record_consumption(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        shop_id: Uuid,
    ) -> Result<(), StorageError>;
    /// Adds 1 to the `from → to` edge weight at the shop, creating it if needed.
    async fn increment_transition(
        &mut self,
        shop_id: Uuid,
        from_item_id: Uuid,
        to_item_id: Uuid,
    ) -> Result<(), StorageError>;
    async fn transitions(&mut self, shop_id: Uuid) -> Result<Vec<TransitionEdge>, StorageError>;
    /// Replaces the shop's stored order; position = index in `order`.
    async fn replace_order(&mut self, shop_id: Uuid, order: &[Uuid]) -> Result<(), StorageError>;
}

/// A user's append-only change log, pulled by clients.
#[async_trait]
pub trait ChangeLog: Send {
    async fn append(
        &mut self,
        user_id: Uuid,
        command_id: Uuid,
        entity: &ChangedEntity,
    ) -> Result<(), StorageError>;
}
