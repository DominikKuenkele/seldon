use std::sync::Arc;

use mongodb::bson::oid::ObjectId;

use crate::{
    domain,
    entities::{
        basket::{Basket, BasketItem},
        item::Item,
    },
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

    pub async fn get_basket(&self, basket_id: ObjectId) -> Option<Basket> {
        self.basket_repository.get_basket(basket_id).await
    }

    pub async fn add_item(&self, basket_id: ObjectId, item_name: &str) -> Result<(), String> {
        let matching_items = self.item_repository.search_item(item_name).await;

        let (item_id, item_name) = match matching_items.first() {
            Some(item) => {
                let id = item.id.ok_or("Item gas no ID")?;
                (id, item.name.clone())
            }
            None => {
                let id = self
                    .item_repository
                    .save_item(Item {
                        id: None,
                        name: item_name.to_string(),
                    })
                    .await?;
                (id, item_name.to_string())
            }
        };

        self.basket_repository
            .add_item(
                basket_id,
                BasketItem {
                    item_id,
                    name: item_name,
                },
            )
            .await
    }

    pub async fn remove_item(&self, basket_id: ObjectId, item_id: ObjectId) -> Result<(), String> {
        self.basket_repository.remove_item(basket_id, item_id).await
    }

    pub async fn consume_item(
        &self,
        basket_id: ObjectId,
        item: ObjectId,
        shop_id: ObjectId,
    ) -> Result<(), String> {
        let prev_item = self.basket_repository.consume_item(basket_id, item).await?;

        if item != prev_item.unwrap_or_default() {
            self.shop_repository
                .update_layout(shop_id, item, prev_item)
                .await?;
        }

        match self.shop_repository.get_shop(shop_id).await {
            Some(shop) => {
                let solved = self.graph_service.solve_graph(&shop.layout);
                self.shop_repository.update_order(shop_id, solved).await?
            }
            None => (),
        };

        Ok(())
    }
}
