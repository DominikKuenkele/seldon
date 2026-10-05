use uuid::Uuid;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BasketSnapshot {
    pub id: Uuid,
    pub name: String,
    pub version: i64,
    pub items: Vec<BasketItemSnapshot>,
    pub member_count: i32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BasketItemSnapshot {
    pub id: Uuid,
    pub canonical_item_id: Uuid,
    pub name: String,
    pub amount: String,
}
