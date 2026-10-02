use uuid::Uuid;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SharedEntity {
    Basket(Uuid),
    Shop(Uuid),
}

impl SharedEntity {
    pub fn kind(self) -> &'static str {
        match self {
            Self::Basket(_) => "basket",
            Self::Shop(_) => "shop",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Member {
    pub user_id: Uuid,
    pub email: Option<String>,
}
