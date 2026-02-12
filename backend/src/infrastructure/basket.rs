use std::sync::Arc;

use mongodb::{
    Collection, Database,
    bson::{doc, oid::ObjectId},
    options::ReturnDocument,
};

use crate::entities::basket::{Basket, BasketItem};

const BASKET_COLLECTION: &str = "basket";

pub struct Repository {
    collection: Collection<Basket>,
}

impl Repository {
    pub fn new(database: Arc<Database>) -> Self {
        Self {
            collection: database.collection(BASKET_COLLECTION),
        }
    }

    pub async fn get_basket(&self, basket_id: ObjectId) -> Option<Basket> {
        match self.collection.find_one(doc! {"_id": basket_id}).await {
            Ok(item) => item,
            Err(e) => {
                eprintln!("Failed to read db: {}", e);
                return None;
            }
        }
    }

    pub async fn add_item(&self, basket_id: ObjectId, item: BasketItem) -> Result<(), String> {
        let item_bson = mongodb::bson::to_bson(&item)
            .map_err(|e| format!("Failed to serialize item: {}", e))?;

        let result = self
            .collection
            .update_one(
                doc! {
                    "_id": basket_id,
                    "items.item_id": {"$ne": item.item_id}
                },
                doc! {
                    "$push": {"items": item_bson}
                },
            )
            .await
            .map_err(|e| e.to_string())?;

        if result.matched_count == 0 {
            return Err("Item already in basket".into());
        }

        Ok(())
    }

    pub async fn remove_item(&self, basket_id: ObjectId, item_id: ObjectId) -> Result<(), String> {
        let result = self
            .collection
            .update_one(
                doc! { "_id": basket_id },
                doc! {
                    "$pull": {
                        "items": { "item_id": item_id }
                    }
                },
            )
            .await
            .map_err(|e| format!("Database error: {}", e))?;

        if result.modified_count == 0 {
            return Err("Item not found in basket".to_string());
        }

        Ok(())
    }

    pub async fn consume_item(
        &self,
        basket_id: ObjectId,
        item: ObjectId,
    ) -> Result<Option<ObjectId>, String> {
        let result = self
            .collection
            .find_one_and_update(
                doc! { "_id": basket_id, "items.item_id": item },
                doc! {
                    "$pull": { "items": { "item_id": item } },
                    "$set": { "last_consumed_item": item }
                },
            )
            .return_document(ReturnDocument::Before)
            .await
            .map_err(|e| format!("Database error: {}", e))?
            .ok_or("Item not found in basket")?;

        Ok(result.last_consumed_item)
    }
}
