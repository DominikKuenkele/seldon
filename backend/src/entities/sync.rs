use uuid::Uuid;

use crate::entities::{basket::BasketSnapshot, shop::ShopSnapshot};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Change {
    pub cursor: i64,
    pub command_id: Uuid,
    pub entity: ChangedEntity,
}

/// `snapshot: None` means deleted.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ChangedEntity {
    Basket {
        id: Uuid,
        version: i64,
        snapshot: Option<BasketSnapshot>,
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
}
