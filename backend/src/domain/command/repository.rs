//! Repositories taking a `user_id` only match non-deleted entities that user is a member of.

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::error::StorageError,
    entities::{
        basket::BasketItemSnapshot,
        command::CommandOutcome,
        membership::{Member, SharedEntity},
        ordering::ShopConsumption,
        shop::{BumpedShop, ShopLocation},
        sync::{Change, ChangedEntity, LiveEntity},
    },
};

#[async_trait]
pub trait CommandRepository: Send + Sync {
    /// Holds a global lock until commit: commands write into several users' change
    /// logs, which must commit in cursor order.
    async fn begin(&self) -> Result<Box<dyn CommandUnitOfWork>, StorageError>;

    /// Without the lock; any write fails. Every read sees the same snapshot.
    async fn begin_read_only(&self) -> Result<Box<dyn CommandUnitOfWork>, StorageError>;
}

#[async_trait]
pub trait CommandUnitOfWork: Send {
    fn processed_commands(&mut self) -> &mut dyn ProcessedCommands;
    fn members(&mut self) -> &mut dyn MemberRepository;
    fn accounts(&mut self) -> &mut dyn AccountRepository;
    fn baskets(&mut self) -> &mut dyn BasketRepository;
    fn basket_items(&mut self) -> &mut dyn BasketItemRepository;
    fn shops(&mut self) -> &mut dyn ShopRepository;
    fn catalog(&mut self) -> &mut dyn ItemCatalog;
    fn ordering(&mut self) -> &mut dyn OrderingRepository;
    fn change_log(&mut self) -> &mut dyn ChangeLog;

    async fn commit(self: Box<Self>) -> Result<(), StorageError>;
}

#[async_trait]
pub trait ProcessedCommands: Send {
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
    async fn version(
        &mut self,
        basket_id: Uuid,
        user_id: Uuid,
    ) -> Result<Option<i64>, StorageError>;
    async fn id_taken(&mut self, basket_id: Uuid) -> Result<bool, StorageError>;
    async fn insert(&mut self, basket_id: Uuid, name: &str) -> Result<(), StorageError>;
    async fn rename(
        &mut self,
        basket_id: Uuid,
        user_id: Uuid,
        name: &str,
    ) -> Result<(), StorageError>;
    async fn soft_delete(&mut self, basket_id: Uuid, user_id: Uuid) -> Result<i64, StorageError>;
    async fn increment_version(
        &mut self,
        basket_id: Uuid,
        user_id: Uuid,
    ) -> Result<i64, StorageError>;
    /// A delete once the basket is deleted, so callers can't log an upsert for it.
    async fn current_state(&mut self, basket_id: Uuid) -> Result<ChangedEntity, StorageError>;
}

#[async_trait]
pub trait BasketItemRepository: Send {
    async fn id_taken(&mut self, basket_item_id: Uuid) -> Result<bool, StorageError>;
    async fn active(
        &mut self,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<Option<BasketItemSnapshot>, StorageError>;
    async fn active_for_item(
        &mut self,
        basket_id: Uuid,
        item_id: Uuid,
    ) -> Result<Option<BasketItemSnapshot>, StorageError>;
    async fn reactivate(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_id: Uuid,
        display_name: &str,
        amount: &str,
    ) -> Result<bool, StorageError>;
    async fn insert(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_id: Uuid,
        display_name: &str,
        amount: &str,
    ) -> Result<bool, StorageError>;
    async fn set_amount(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        amount: &str,
    ) -> Result<bool, StorageError>;
    async fn remove(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<bool, StorageError>;
    async fn consume(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
    ) -> Result<Option<Uuid>, StorageError>;
}

#[async_trait]
pub trait ShopRepository: Send {
    async fn version(&mut self, shop_id: Uuid, user_id: Uuid) -> Result<Option<i64>, StorageError>;
    async fn id_taken(&mut self, shop_id: Uuid) -> Result<bool, StorageError>;
    async fn insert(&mut self, shop_id: Uuid, name: &str) -> Result<(), StorageError>;
    async fn rename(
        &mut self,
        shop_id: Uuid,
        user_id: Uuid,
        name: &str,
    ) -> Result<(), StorageError>;
    async fn soft_delete(&mut self, shop_id: Uuid, user_id: Uuid) -> Result<i64, StorageError>;
    async fn increment_version(
        &mut self,
        shop_id: Uuid,
        user_id: Uuid,
    ) -> Result<BumpedShop, StorageError>;
    async fn set_location(
        &mut self,
        shop_id: Uuid,
        user_id: Uuid,
        location: Option<ShopLocation>,
    ) -> Result<(), StorageError>;
    /// A delete once the shop is deleted. The order comes from the shop's latest
    /// change-log snapshot; there's no order table.
    async fn current_state(&mut self, shop_id: Uuid) -> Result<ChangedEntity, StorageError>;
}

#[async_trait]
pub trait ItemCatalog: Send {
    async fn upsert(
        &mut self,
        canonical_name: &str,
        display_name: &str,
    ) -> Result<Uuid, StorageError>;
}

#[async_trait]
pub trait OrderingRepository: Send {
    async fn record_consumption(
        &mut self,
        user_id: Uuid,
        basket_id: Uuid,
        basket_item_id: Uuid,
        shop_id: Uuid,
        consumed_at_ms: i64,
    ) -> Result<(), StorageError>;
    /// The `limit` most recent, ordered by user, basket and purchase, as `graph::trips`
    /// expects.
    async fn shop_consumptions(
        &mut self,
        shop_id: Uuid,
        limit: i64,
    ) -> Result<Vec<ShopConsumption>, StorageError>;
}

#[async_trait]
pub trait ChangeLog: Send {
    async fn append(
        &mut self,
        recipients: &[Uuid],
        command_id: Uuid,
        entity: &ChangedEntity,
    ) -> Result<(), StorageError>;
    async fn changes_after(
        &mut self,
        user_id: Uuid,
        after_cursor: i64,
        limit: i64,
    ) -> Result<Vec<Change>, StorageError>;
    async fn latest_cursor(&mut self, user_id: Uuid) -> Result<i64, StorageError>;
}

#[async_trait]
pub trait AccountRepository: Send {
    async fn is_guest(&mut self, user_id: Uuid) -> Result<bool, StorageError>;
    async fn verified_email(&mut self, user_id: Uuid) -> Result<Option<String>, StorageError>;
    async fn memberships(&mut self, user_id: Uuid) -> Result<Vec<SharedEntity>, StorageError>;
    async fn transfer_history(&mut self, from: Uuid, to: Uuid) -> Result<(), StorageError>;
    async fn delete_user(&mut self, user_id: Uuid) -> Result<(), StorageError>;
}

#[async_trait]
pub trait MemberRepository: Send {
    async fn ids(&mut self, entity: SharedEntity) -> Result<Vec<Uuid>, StorageError>;
    async fn live_entities(&mut self, user_id: Uuid) -> Result<Vec<LiveEntity>, StorageError>;
    async fn list(&mut self, entity: SharedEntity) -> Result<Vec<Member>, StorageError>;
    /// Everyone sharing any live basket or shop with `user_id` who can be shared with.
    async fn contacts(&mut self, user_id: Uuid) -> Result<Vec<Member>, StorageError>;
    async fn add(&mut self, entity: SharedEntity, user_id: Uuid) -> Result<bool, StorageError>;
    async fn remove(&mut self, entity: SharedEntity, user_id: Uuid) -> Result<bool, StorageError>;
    async fn find_users_by_verified_email(
        &mut self,
        email: &str,
    ) -> Result<Vec<Uuid>, StorageError>;
}
