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
