use uuid::Uuid;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ItemSuggestion {
    pub id: Uuid,
    pub name: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ItemCandidate {
    pub id: Uuid,
    pub name: String,
    pub purchases: i64,
    pub last_used_ms: i64,
}

#[derive(Debug, PartialEq, Eq)]
pub enum DeleteOutcome {
    Deleted,
    NotFound,
    InUse,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Purchase {
    pub item_id: Uuid,
    pub name: String,
    pub shop_id: Uuid,
    pub consumed_at_ms: i64,
}

#[derive(Debug, Clone, PartialEq)]
pub struct ItemStats {
    pub item_id: Uuid,
    pub name: String,
    pub purchase_days: usize,
    pub last_purchase_ms: i64,
    pub interval_days: f64,
    pub shop_ids: Vec<Uuid>,
}

/// The aggregation's limits, and the thresholds the app decides with, so they can change
/// without an app release.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct RecommendationSettings {
    pub min_purchase_days: usize,
    pub max_items: usize,
    pub due_fraction: f64,
    pub max_overdue_factor: f64,
    pub recent_days: u32,
    pub max_shown: u32,
}

#[derive(Debug, Clone, PartialEq)]
pub struct BasketStats {
    pub settings: RecommendationSettings,
    pub items: Vec<ItemStats>,
}
