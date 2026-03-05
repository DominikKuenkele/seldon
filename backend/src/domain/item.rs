use std::sync::Arc;

use mongodb::bson::oid::ObjectId;

use crate::{entities::item::Item, infrastructure};

pub struct Handler {
    repository: Arc<infrastructure::item::Repository>,
    shop_repository: Arc<infrastructure::shop::Repository>,
    basket_repository: Arc<infrastructure::basket::Repository>,
}

impl Handler {
    pub fn new(
        repository: Arc<infrastructure::item::Repository>,
        shop_repository: Arc<infrastructure::shop::Repository>,
        basket_repository: Arc<infrastructure::basket::Repository>,
    ) -> Self {
        Self {
            repository,
            shop_repository,
            basket_repository,
        }
    }

    pub async fn get_item(&self, id: ObjectId) -> Option<Item> {
        self.repository.get_item(id).await
    }

    pub async fn search_items_for_user(
        &self,
        user_id: ObjectId,
        query: &str,
        basket_id: ObjectId,
    ) -> Vec<Item> {
        let mut item_ids = self
            .shop_repository
            .get_all_item_ids_for_user(user_id)
            .await;

        let basket_item_ids = self
            .basket_repository
            .get_item_ids(basket_id, user_id)
            .await;

        item_ids.retain(|id| !basket_item_ids.contains(id));

        if item_ids.is_empty() {
            return vec![];
        }

        self.repository.search_items_by_ids(item_ids, query).await
    }
}
