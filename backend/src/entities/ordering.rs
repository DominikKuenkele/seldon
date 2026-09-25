use uuid::Uuid;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PrecedenceEdge {
    pub before_item_id: Uuid,
    pub after_item_id: Uuid,
    pub weight: i32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ShopGraph {
    pub shop_id: Uuid,
    pub nodes: Vec<GraphNode>,
    pub edges: Vec<PrecedenceEdge>,
    pub conflicts: i32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct GraphNode {
    pub item_id: Uuid,
    pub display_name: Option<String>,
    pub position: Option<i32>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Consumption {
    pub sequence: i64,
    pub basket_item_id: Uuid,
    pub item_id: Uuid,
    pub display_name: String,
    pub shop_id: Uuid,
    pub consumed_at_ms: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ShopConsumption {
    pub user_id: Uuid,
    pub basket_id: Uuid,
    pub item_id: Uuid,
    pub consumed_at_ms: i64,
}
