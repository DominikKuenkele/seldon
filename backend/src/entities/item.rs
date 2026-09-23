use uuid::Uuid;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ItemSuggestion {
    pub id: Uuid,
    pub name: String,
}
