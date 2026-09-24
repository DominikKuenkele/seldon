use uuid::Uuid;

/// Something that can be shared: a set of members with equal, full rights.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SharedEntity {
    Basket(Uuid),
    Shop(Uuid),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Member {
    pub user_id: Uuid,
    pub email: String,
}
