use std::sync::Arc;

use mongodb::bson::oid::ObjectId;

use crate::{
    domain,
    entities::basket::{Basket, BasketItem, BasketMetadata},
    infrastructure,
};

pub struct Handler {
    basket_repository: Arc<infrastructure::basket::Repository>,
    item_repository: Arc<infrastructure::item::Repository>,
    shop_repository: Arc<infrastructure::shop::Repository>,
    graph_service: Arc<domain::graph::Service>,
}

impl Handler {
    pub fn new(
        basket_repository: Arc<infrastructure::basket::Repository>,
        item_repository: Arc<infrastructure::item::Repository>,
        shop_repository: Arc<infrastructure::shop::Repository>,
        graph_service: Arc<domain::graph::Service>,
    ) -> Self {
        Self {
            basket_repository,
            item_repository,
            shop_repository,
            graph_service,
        }
    }

    pub async fn list_baskets(&self, user_id: ObjectId) -> Vec<BasketMetadata> {
        self.basket_repository.list_baskets(user_id).await
    }

    pub async fn add_basket(&self, basket: Basket, user_id: ObjectId) -> Result<ObjectId, String> {
        self.basket_repository.add_basket(basket, user_id).await
    }

    pub async fn delete_basket(
        &self,
        basket_id: ObjectId,
        user_id: ObjectId,
    ) -> Result<(), String> {
        self.basket_repository
            .delete_basket(basket_id, user_id)
            .await
    }

    pub async fn get_basket(
        &self,
        basket_id: ObjectId,
        user_id: ObjectId,
        shop_id: Option<ObjectId>,
    ) -> Option<Basket> {
        let mut basket = self
            .basket_repository
            .get_basket(basket_id, user_id)
            .await?;

        if let Some(shop_id) = shop_id {
            if let Some(shop) = self.shop_repository.get_shop(shop_id, user_id).await {
                let order_map: std::collections::HashMap<ObjectId, usize> = shop
                    .order
                    .iter()
                    .enumerate()
                    .map(|(idx, item_id)| (*item_id, idx))
                    .collect();

                basket.items.sort_by(|a, b| {
                    let pos_a = order_map.get(&a.item_id).unwrap_or(&usize::MAX);
                    let pos_b = order_map.get(&b.item_id).unwrap_or(&usize::MAX);
                    pos_a.cmp(pos_b)
                });
            }
        }

        Some(basket)
    }

    pub async fn add_item(
        &self,
        basket_id: ObjectId,
        item_name: &str,
        user_id: ObjectId,
    ) -> Result<(), String> {
        let trimmed_name = item_name.trim();

        if trimmed_name.is_empty() {
            return Err("Item name cannot be empty".to_string());
        }

        let item_id = self.item_repository.find_or_create(trimmed_name).await?;

        self.basket_repository
            .add_item(
                basket_id,
                BasketItem {
                    item_id,
                    name: trimmed_name.to_string(),
                },
                user_id,
            )
            .await
    }

    pub async fn remove_item(
        &self,
        basket_id: ObjectId,
        item_id: ObjectId,
        user_id: ObjectId,
    ) -> Result<(), String> {
        self.basket_repository
            .remove_item(basket_id, item_id, user_id)
            .await
    }

    pub async fn consume_item(
        &self,
        basket_id: ObjectId,
        item: ObjectId,
        shop_id: ObjectId,
        user_id: ObjectId,
    ) -> Result<(), String> {
        let prev_item = self
            .basket_repository
            .consume_item(basket_id, item, user_id)
            .await?;

        if item != prev_item.unwrap_or_default() {
            self.shop_repository
                .update_layout(shop_id, item, prev_item, user_id)
                .await?;
        }

        match self.shop_repository.get_shop(shop_id, user_id).await {
            Some(shop) => {
                let solved = self.graph_service.solve_graph(&shop.layout);
                self.shop_repository
                    .update_order(shop_id, solved, user_id)
                    .await?
            }
            None => (),
        };

        Ok(())
    }
}
