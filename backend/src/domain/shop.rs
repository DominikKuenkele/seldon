use std::sync::Arc;

use mongodb::bson::oid::ObjectId;

use crate::{entities::shop::Shop, infrastructure};

pub struct Handler {
    shop_repository: Arc<infrastructure::shop::Repository>,
}

impl Handler {
    pub fn new(shop_repository: Arc<infrastructure::shop::Repository>) -> Self {
        Self { shop_repository }
    }

    pub async fn get_shop(&self, shop_id: ObjectId) -> Option<Shop> {
        self.shop_repository.get_shop(shop_id).await
    }
}
