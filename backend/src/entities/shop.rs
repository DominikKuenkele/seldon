use uuid::Uuid;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ShopSnapshot {
    pub id: Uuid,
    pub name: String,
    pub version: i64,
    pub ordered_item_ids: Vec<Uuid>,
    pub member_count: i32,
}
