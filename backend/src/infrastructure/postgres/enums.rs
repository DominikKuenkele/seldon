use crate::entities::{client::ClientPlatform, user::UserKind};

#[derive(Debug, Clone, Copy, PartialEq, Eq, sqlx::Type)]
#[sqlx(type_name = "entity_type", rename_all = "snake_case")]
pub(crate) enum EntityType {
    Basket,
    Shop,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, sqlx::Type)]
#[sqlx(type_name = "change_operation", rename_all = "snake_case")]
pub(crate) enum ChangeOperation {
    Upsert,
    Delete,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, sqlx::Type)]
#[sqlx(type_name = "client_platform", rename_all = "snake_case")]
pub(crate) enum ClientPlatformColumn {
    Android,
    Web,
}

impl From<ClientPlatform> for ClientPlatformColumn {
    fn from(platform: ClientPlatform) -> Self {
        match platform {
            ClientPlatform::Android => Self::Android,
            ClientPlatform::Web => Self::Web,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, sqlx::Type)]
#[sqlx(type_name = "user_kind", rename_all = "snake_case")]
pub(crate) enum UserKindColumn {
    Anonymous,
    Direct,
    Oidc,
}

impl From<UserKind> for UserKindColumn {
    fn from(kind: UserKind) -> Self {
        match kind {
            UserKind::Anonymous => Self::Anonymous,
            UserKind::Direct => Self::Direct,
            UserKind::Oidc => Self::Oidc,
        }
    }
}

impl From<UserKindColumn> for UserKind {
    fn from(kind: UserKindColumn) -> Self {
        match kind {
            UserKindColumn::Anonymous => Self::Anonymous,
            UserKindColumn::Direct => Self::Direct,
            UserKindColumn::Oidc => Self::Oidc,
        }
    }
}
