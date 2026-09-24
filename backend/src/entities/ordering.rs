use uuid::Uuid;

/// `to` was consumed right after `from` in the same basket at a shop,
/// `weight` times.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct TransitionEdge {
    pub from_item_id: Uuid,
    pub to_item_id: Uuid,
    pub weight: i32,
}

/// A shop's ordering internals, for debug views.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ShopGraph {
    pub shop_id: Uuid,
    /// Solved order first (by `position`), then any item that has edges but
    /// no stored position yet.
    pub nodes: Vec<GraphNode>,
    pub edges: Vec<TransitionEdge>,
    /// Score of the stored order — what the solver maximized.
    pub score: i32,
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

/// A shopper's most recent consumption in a basket at a shop.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct LastConsumption {
    pub item_id: Uuid,
    pub consumed_at_ms: i64,
}
