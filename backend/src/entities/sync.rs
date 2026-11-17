use uuid::Uuid;

use crate::entities::{basket::BasketSnapshot, membership::SharedEntity, shop::ShopSnapshot};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Change {
    pub cursor: i64,
    pub command_id: Uuid,
    pub created_at_ms: i64,
    pub entity: ChangedEntity,
}

/// `snapshot: None` means deleted.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ChangedEntity {
    Basket {
        id: Uuid,
        version: i64,
        snapshot: Option<BasketSnapshot>,
        moved_out: Vec<Uuid>,
    },
    Shop {
        id: Uuid,
        version: i64,
        snapshot: Option<ShopSnapshot>,
    },
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChangesPage {
    pub changes: Vec<Change>,
    pub next_cursor: i64,
    pub has_more: bool,
    /// Only on the last page: what the tables hold at `next_cursor`, so a client can
    /// tell when its replica no longer matches them.
    pub live_entities: Option<Vec<LiveEntity>>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct LiveEntity {
    pub entity: SharedEntity,
    pub version: i64,
    pub member_count: i32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SyncState {
    pub baskets: Vec<BasketSnapshot>,
    pub shops: Vec<ShopSnapshot>,
    pub cursor: i64,
}
