use uuid::Uuid;

use crate::entities::shop::ShopLocation;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Command {
    CreateBasket {
        basket_id: Uuid,
        name: String,
    },
    DeleteBasket {
        basket_id: Uuid,
        expected_version: i64,
    },
    RenameBasket {
        basket_id: Uuid,
        name: String,
        expected_version: i64,
    },
    CreateShop {
        shop_id: Uuid,
        name: String,
    },
    DeleteShop {
        shop_id: Uuid,
        expected_version: i64,
    },
    RenameShop {
        shop_id: Uuid,
        name: String,
        expected_version: i64,
    },
    SetShopLocation {
        shop_id: Uuid,
        location: Option<ShopLocation>,
        expected_version: i64,
    },
    AddBasketItem {
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_name: String,
        amount: String,
        expected_basket_version: i64,
    },
    SetBasketItemAmount {
        basket_id: Uuid,
        basket_item_id: Uuid,
        amount: String,
        expected_basket_version: i64,
    },
    RemoveBasketItem {
        basket_id: Uuid,
        basket_item_id: Uuid,
        expected_basket_version: i64,
    },
    MoveBasketItem {
        source_basket_id: Uuid,
        basket_item_id: Uuid,
        expected_source_version: i64,
        target_basket_id: Uuid,
        target_basket_item_id: Uuid,
        expected_target_version: i64,
    },
    ConsumeBasketItem {
        basket_id: Uuid,
        basket_item_id: Uuid,
        shop_id: Uuid,
        expected_basket_version: i64,
        /// By the shopper's device clock; 0 if unknown.
        consumed_at_ms: i64,
    },
}

impl Command {
    pub fn name(&self) -> &'static str {
        match self {
            Self::CreateBasket { .. } => "create_basket",
            Self::DeleteBasket { .. } => "delete_basket",
            Self::RenameBasket { .. } => "rename_basket",
            Self::CreateShop { .. } => "create_shop",
            Self::DeleteShop { .. } => "delete_shop",
            Self::RenameShop { .. } => "rename_shop",
            Self::SetShopLocation { .. } => "set_shop_location",
            Self::AddBasketItem { .. } => "add_basket_item",
            Self::SetBasketItemAmount { .. } => "set_basket_item_amount",
            Self::RemoveBasketItem { .. } => "remove_basket_item",
            Self::MoveBasketItem { .. } => "move_basket_item",
            Self::ConsumeBasketItem { .. } => "consume_basket_item",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum CommandOutcome {
    Accepted,
    Rejected {
        code: RejectionCode,
        message: String,
    },
}

impl CommandOutcome {
    pub fn rejected(code: RejectionCode, message: impl Into<String>) -> Self {
        Self::Rejected {
            code,
            message: message.into(),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RejectionCode {
    InvalidCommandId,
    InvalidEntityId,
    MissingCommand,
    InvalidItemName,
    InvalidName,
    InvalidAmount,
    InvalidLocation,
    IdConflict,
    BasketNotFound,
    ShopNotFound,
    BasketItemNotFound,
    ItemAlreadyInBasket,
    VersionConflict,
    Unknown,
}

impl RejectionCode {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::InvalidCommandId => "invalid_command_id",
            Self::InvalidEntityId => "invalid_entity_id",
            Self::MissingCommand => "missing_command",
            Self::InvalidItemName => "invalid_item_name",
            Self::InvalidName => "invalid_name",
            Self::InvalidAmount => "invalid_amount",
            Self::InvalidLocation => "invalid_location",
            Self::IdConflict => "id_conflict",
            Self::BasketNotFound => "basket_not_found",
            Self::ShopNotFound => "shop_not_found",
            Self::BasketItemNotFound => "basket_item_not_found",
            Self::ItemAlreadyInBasket => "item_already_in_basket",
            Self::VersionConflict => "version_conflict",
            Self::Unknown => "unknown",
        }
    }

    pub fn parse(code: &str) -> Self {
        [
            Self::InvalidCommandId,
            Self::InvalidEntityId,
            Self::MissingCommand,
            Self::InvalidItemName,
            Self::InvalidName,
            Self::InvalidAmount,
            Self::InvalidLocation,
            Self::IdConflict,
            Self::BasketNotFound,
            Self::ShopNotFound,
            Self::BasketItemNotFound,
            Self::ItemAlreadyInBasket,
            Self::VersionConflict,
        ]
        .into_iter()
        .find(|known| known.as_str() == code)
        .unwrap_or(Self::Unknown)
    }
}
