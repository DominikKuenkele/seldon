use uuid::Uuid;

/// A client mutation, already parsed out of its wire format.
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
    CreateShop {
        shop_id: Uuid,
        name: String,
    },
    DeleteShop {
        shop_id: Uuid,
        expected_version: i64,
    },
    AddBasketItem {
        basket_id: Uuid,
        basket_item_id: Uuid,
        item_name: String,
        expected_basket_version: i64,
    },
    RemoveBasketItem {
        basket_id: Uuid,
        basket_item_id: Uuid,
        expected_basket_version: i64,
    },
    ConsumeBasketItem {
        basket_id: Uuid,
        basket_item_id: Uuid,
        shop_id: Uuid,
        expected_basket_version: i64,
        /// When the shopper ticked it off, by their device's clock (ms since
        /// epoch); 0 if unknown.
        consumed_at_ms: i64,
    },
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
    BasketNotFound,
    ShopNotFound,
    BasketItemNotFound,
    ItemAlreadyInBasket,
    VersionConflict,
    /// A code read back from storage that this build doesn't know.
    Unknown,
}

impl RejectionCode {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::InvalidCommandId => "invalid_command_id",
            Self::InvalidEntityId => "invalid_entity_id",
            Self::MissingCommand => "missing_command",
            Self::InvalidItemName => "invalid_item_name",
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
