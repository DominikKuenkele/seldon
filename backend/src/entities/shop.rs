use uuid::Uuid;

/// Full state of a shop as sent to clients after every change, including its
/// learned purchase order (canonical item ids).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ShopSnapshot {
    pub id: Uuid,
    pub name: String,
    pub version: i64,
    pub ordered_item_ids: Vec<Uuid>,
    /// How many users it's shared with (1 = not shared).
    pub member_count: i32,
}
