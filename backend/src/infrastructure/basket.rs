use std::{sync::Arc, vec};

use futures::TryStreamExt;
use mongodb::{
    Collection, Database,
    bson::{doc, oid::ObjectId},
    options::ReturnDocument,
};

use crate::entities::basket::{Basket, BasketItem, BasketMetadata, ConsumedItem};

const LAST_CONSUMED_TTL_SECONDS: i64 = 60; // 60 minutes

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

    pub async fn list_baskets(&self, user_id: ObjectId) -> Vec<BasketMetadata> {
        let items = match self.collection.find(doc! {"access_users": user_id}).await {
            Ok(cursor) => cursor.try_collect().await.unwrap_or_else(|_| vec![]),
            Err(e) => {
                tracing::error!("Failed to list baskets for user {}: {}", user_id, e);
                return vec![];
            }
        };

        items
            .iter()
            .map(|basket| BasketMetadata {
                id: basket.id,
                name: basket.name.clone(),
            })
            .collect()
    }

    pub async fn add_basket(
        &self,
        mut basket: Basket,
        user_id: ObjectId,
    ) -> Result<ObjectId, String> {
        basket.access_users = vec![user_id];
        let result = self
            .collection
            .insert_one(&basket)
            .await
            .map_err(|e| format!("Database error: {}", e))?;

        result
            .inserted_id
            .as_object_id()
            .ok_or_else(|| "Invalid ID returned".to_string())
    }

    pub async fn delete_basket(
        &self,
        basket_id: ObjectId,
        user_id: ObjectId,
    ) -> Result<(), String> {
        let result = self
            .collection
            .delete_one(doc! {"_id": basket_id, "access_users": user_id})
            .await
            .map_err(|e| format!("Database error: {}", e))?;

        if result.deleted_count == 0 {
            return Err("Basket not found".to_string());
        }

        Ok(())
    }

    pub async fn get_basket(&self, basket_id: ObjectId, user_id: ObjectId) -> Option<Basket> {
        match self
            .collection
            .find_one(doc! {"_id": basket_id, "access_users": user_id})
            .await
        {
            Ok(item) => item,
            Err(e) => {
                tracing::error!(
                    "Failed to get basket {} for user {}: {}",
                    basket_id,
                    user_id,
                    e
                );
                return None;
            }
        }
    }

    pub async fn add_item(
        &self,
        basket_id: ObjectId,
        item: BasketItem,
        user_id: ObjectId,
    ) -> Result<(), String> {
        let item_bson = mongodb::bson::to_bson(&item)
            .map_err(|e| format!("Failed to serialize item: {}", e))?;

        let result = self
            .collection
            .update_one(
                doc! {
                    "_id": basket_id,
                    "access_users": user_id,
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

    pub async fn remove_item(
        &self,
        basket_id: ObjectId,
        item_id: ObjectId,
        user_id: ObjectId,
    ) -> Result<(), String> {
        let result = self
            .collection
            .update_one(
                doc! { "_id": basket_id, "access_users": user_id },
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
        user_id: ObjectId,
    ) -> Result<Option<ObjectId>, String> {
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_secs() as i64;

        let consumed_item = ConsumedItem {
            item_id: item,
            consumed_at: now,
        };

        let result = self
            .collection
            .find_one_and_update(
                doc! { "_id": basket_id, "access_users": user_id, "items.item_id": item },
                doc! {
                    "$pull": { "items": { "item_id": item } },
                    "$set": { 
                        format!("last_consumed_per_user.{}", user_id): mongodb::bson::to_bson(&consumed_item)
                            .map_err(|e| format!("Serialization error: {}", e))?
                    }
                },
            )
            .return_document(ReturnDocument::Before)
            .await
            .map_err(|e| format!("Database error: {}", e))?
            .ok_or("Item not found in basket")?;

        if let Some(prev_consumed) = result.last_consumed_per_user.get(&user_id) {
            if now - prev_consumed.consumed_at <= LAST_CONSUMED_TTL_SECONDS {
                return Ok(Some(prev_consumed.item_id));
            }
        }

        Ok(None)
    }

    pub async fn get_item_ids(&self, basket_id: ObjectId, user_id: ObjectId) -> Vec<ObjectId> {
        match self
            .collection
            .find_one(doc! {"_id": basket_id, "access_users": user_id})
            .await
        {
            Ok(Some(basket)) => basket.items.into_iter().map(|item| item.item_id).collect(),
            Ok(None) => vec![],
            Err(e) => {
                tracing::error!(
                    "Failed to get basket item IDs for basket {} user {}: {}",
                    basket_id,
                    user_id,
                    e
                );
                vec![]
            }
        }
    }
}
