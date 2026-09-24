//! Persistence ports for command handling. Every repository handed out by a
//! `CommandUnitOfWork` works inside that unit's single transaction.
//!
//! Basket/shop lookups and mutations taking a `user_id` only ever match
//! non-deleted entities that user is a member of.

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::error::StorageError,
    entities::{
        basket::BasketSnapshot,
        command::CommandOutcome,
        membership::{Member, SharedEntity},
        ordering::{LastConsumption, TransitionEdge},
        shop::ShopSnapshot,
        sync::{Change, ChangedEntity},
    },
};

#[async_trait]
pub trait CommandRepository: Send + Sync {
    /// Opens a unit of work holding a global lock until it commits or is
    /// dropped, serializing all command transactions. A command writes into
    /// the change logs of every member of the entity it touches, i.e. into
    /// other users' logs. Without one lock covering all of them, two
    /// transactions could append to the same log and commit out of cursor
    /// order (cursors are allocated at write time, not commit time),
    /// permanently skipping an entry for a client that already advanced past
    /// the higher cursor; two members could also both pass the same
    /// expected-version check. Fine at family scale; per-entity locking would
    /// be the upgrade path.
    async fn begin(&self) -> Result<Box<dyn CommandUnitOfWork>, StorageError>;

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
    fn members(&mut self) -> &mut dyn MemberRepository;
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
        user_id: Uuid,
    ) -> Result<Option<i64>, StorageError>;
    /// Creates it with no members; add the creator via `members()`.
    async fn insert(&mut self, basket_id: Uuid, name: &str) -> Result<(), StorageError>;
    /// Soft-deletes and bumps the version; returns the new version.
    async fn soft_delete(&mut self, basket_id: Uuid, user_id: Uuid) -> Result<i64, StorageError>;
    async fn increment_version(
        &mut self,
        basket_id: Uuid,
        user_id: Uuid,
    ) -> Result<i64, StorageError>;
    async fn snapshot(&mut self, basket_id: Uuid) -> Result<BasketSnapshot, StorageError>;
}

#[async_trait]
pub trait BasketItemRepository: Send {
    /// Revives a removed/consumed row for this item in the basket under the
    /// new `basket_item_id`, resetting `added_at`; `false` if there is none.
    async fn reactivate(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_id: Uuid,
        display_name: &str,
    ) -> Result<bool, StorageError>;
    /// `false` if the item is already active in the basket.
    async fn insert(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_id: Uuid,
        display_name: &str,
    ) -> Result<bool, StorageError>;
    /// Marks an active basket item removed; `false` if it isn't active.
    async fn remove(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<bool, StorageError>;
    /// Like `remove`, returning the catalog item id if removed.
    async fn consume(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<Option<Uuid>, StorageError>;
}

#[async_trait]
pub trait ShopRepository: Send {
    /// Current version, `None` if it doesn't exist.
    async fn version(&mut self, shop_id: Uuid, user_id: Uuid) -> Result<Option<i64>, StorageError>;
    /// Creates it with no members; add the creator via `members()`.
    async fn insert(&mut self, shop_id: Uuid, name: &str) -> Result<(), StorageError>;
    /// Soft-deletes and bumps the version; returns the new version.
    async fn soft_delete(&mut self, shop_id: Uuid, user_id: Uuid) -> Result<i64, StorageError>;
    async fn increment_version(
        &mut self,
        shop_id: Uuid,
        user_id: Uuid,
    ) -> Result<i64, StorageError>;
    async fn name(&mut self, shop_id: Uuid) -> Result<String, StorageError>;
    /// Current state, with the order from the shop's latest snapshot.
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
    /// This user's most recent consumption in the basket at the shop.
    async fn last_consumption(
        &mut self,
        basket_id: Uuid,
        shop_id: Uuid,
        user_id: Uuid,
    ) -> Result<Option<LastConsumption>, StorageError>;
    async fn record_consumption(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        shop_id: Uuid,
        consumed_at_ms: i64,
    ) -> Result<(), StorageError>;
    /// Adds 1 to the `from → to` edge weight at the shop, creating it if needed.
    async fn increment_transition(
        &mut self,
        shop_id: Uuid,
        from_item_id: Uuid,
        to_item_id: Uuid,
    ) -> Result<(), StorageError>;
    async fn transitions(&mut self, shop_id: Uuid) -> Result<Vec<TransitionEdge>, StorageError>;
}

/// The per-user append-only change logs clients pull from.
#[async_trait]
pub trait ChangeLog: Send {
    /// Appends the same entry to each recipient's log.
    async fn append(
        &mut self,
        recipients: &[Uuid],
        command_id: Uuid,
        entity: &ChangedEntity,
    ) -> Result<(), StorageError>;
}

/// Who a basket or shop is shared with. Membership is the only access rule:
/// every member has full rights.
#[async_trait]
pub trait MemberRepository: Send {
    async fn ids(&mut self, entity: SharedEntity) -> Result<Vec<Uuid>, StorageError>;
    async fn list(&mut self, entity: SharedEntity) -> Result<Vec<Member>, StorageError>;
    /// `false` if the user already was a member.
    async fn add(&mut self, entity: SharedEntity, user_id: Uuid) -> Result<bool, StorageError>;
    /// `false` if the user wasn't a member.
    async fn remove(&mut self, entity: SharedEntity, user_id: Uuid) -> Result<bool, StorageError>;
    async fn find_user_by_email(&mut self, email: &str) -> Result<Option<Uuid>, StorageError>;
}
