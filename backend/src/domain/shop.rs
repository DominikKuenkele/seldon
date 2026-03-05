use std::sync::Arc;

use mongodb::bson::oid::ObjectId;

use crate::{
    entities::shop::{Shop, ShopMetadata},
    infrastructure,
};

pub struct Handler {
    shop_repository: Arc<infrastructure::shop::Repository>,
}

impl Handler {
    pub fn new(shop_repository: Arc<infrastructure::shop::Repository>) -> Self {
        Self { shop_repository }
    }

    pub async fn list_shops(&self, user_id: ObjectId) -> Vec<ShopMetadata> {
        self.shop_repository.list_shops(user_id).await
    }

    pub async fn add_shop(&self, shop: Shop, user_id: ObjectId) -> Result<ObjectId, String> {
        self.shop_repository.add_shop(shop, user_id).await
    }

    pub async fn delete_shop(&self, shop_id: ObjectId, user_id: ObjectId) -> Result<(), String> {
        self.shop_repository.delete_shop(shop_id, user_id).await
    }

    pub async fn get_shop(&self, shop_id: ObjectId, user_id: ObjectId) -> Option<Shop> {
        self.shop_repository.get_shop(shop_id, user_id).await
    }
}
