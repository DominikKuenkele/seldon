use uuid::Uuid;

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct ShopLocation {
    pub latitude: f64,
    pub longitude: f64,
}

// Coordinates are validated finite on the way in, so NaN never makes equality partial.
impl Eq for ShopLocation {}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BumpedShop {
    pub version: i64,
    pub name: String,
    pub location: Option<ShopLocation>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ShopSnapshot {
    pub id: Uuid,
    pub name: String,
    pub version: i64,
    pub ordered_item_ids: Vec<Uuid>,
    pub member_count: i32,
    pub location: Option<ShopLocation>,
}
