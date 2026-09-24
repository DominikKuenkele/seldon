use uuid::Uuid;

/// Full state of a basket as sent to clients after every change.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BasketSnapshot {
    pub id: Uuid,
    pub name: String,
    pub version: i64,
    pub items: Vec<BasketItemSnapshot>,
    /// How many users it's shared with (1 = not shared).
    pub member_count: i32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BasketItemSnapshot {
    pub id: Uuid,
    pub canonical_item_id: Uuid,
    pub name: String,
}
