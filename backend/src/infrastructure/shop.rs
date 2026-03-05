use std::sync::Arc;

use futures::TryStreamExt;
use mongodb::{
    Collection, Database,
    bson::{doc, oid::ObjectId},
};

use crate::entities::shop::{Shop, ShopMetadata};

const SHOP_COLLECTION: &str = "shops";
const START_NODE: &str = "000000000000000000000000";

pub struct Repository {
    collection: Collection<Shop>,
}

impl Repository {
    pub fn new(database: Arc<Database>) -> Self {
        Self {
            collection: database.collection(SHOP_COLLECTION),
        }
    }

    pub async fn list_shops(&self, user_id: ObjectId) -> Vec<ShopMetadata> {
        let items = match self.collection.find(doc! {"access_users": user_id}).await {
            Ok(cursor) => cursor.try_collect().await.unwrap_or_else(|_| vec![]),
            Err(e) => {
                tracing::error!("Failed to list shops for user {}: {}", user_id, e);
                return vec![];
            }
        };

        items
            .iter()
            .map(|shop| ShopMetadata {
                id: shop.id,
                name: shop.name.clone(),
            })
            .collect()
    }

    pub async fn add_shop(&self, mut shop: Shop, user_id: ObjectId) -> Result<ObjectId, String> {
        shop.access_users = vec![user_id];
        let result = self
            .collection
            .insert_one(&shop)
            .await
            .map_err(|e| format!("Database error: {}", e))?;

        result
            .inserted_id
            .as_object_id()
            .ok_or_else(|| "Invalid ID returned".to_string())
    }

    pub async fn delete_shop(&self, shop_id: ObjectId, user_id: ObjectId) -> Result<(), String> {
        let result = self
            .collection
            .delete_one(doc! {"_id": shop_id, "access_users": user_id})
            .await
            .map_err(|e| format!("Database error: {}", e))?;

        if result.deleted_count == 0 {
            return Err("Basket not found".to_string());
        }

        Ok(())
    }

    pub async fn get_shop(&self, shop_id: ObjectId, user_id: ObjectId) -> Option<Shop> {
        match self
            .collection
            .find_one(doc! {"_id": shop_id, "access_users": user_id})
            .await
        {
            Ok(item) => item,
            Err(e) => {
                tracing::error!("Failed to get shop {} for user {}: {}", shop_id, user_id, e);
                return None;
            }
        }
    }

    pub async fn update_layout(
        &self,
        shop_id: ObjectId,
        item: ObjectId,
        prev_item: Option<ObjectId>,
        user_id: ObjectId,
    ) -> Result<(), String> {
        let path = match prev_item {
            Some(prev_item) => format!("layout.{}.{}", item, prev_item),
            None => format!("layout.{}.{}", item, START_NODE),
        };

        let result = self
            .collection
            .update_one(
                doc! { "_id": shop_id, "access_users": user_id },
                doc! { "$inc": { path: 1 } },
            )
            .await
            .map_err(|e| format!("Database error: {}", e))?;

        if result.modified_count == 0 {
            return Err("Item not in shop".to_string());
        }

        Ok(())
    }

    pub async fn update_order(
        &self,
        shop_id: ObjectId,
        order: Vec<ObjectId>,
        user_id: ObjectId,
    ) -> Result<(), String> {
        self.collection
            .update_one(
                doc! { "_id": shop_id, "access_users": user_id },
                doc! { "$set": {"order": order } },
            )
            .await
            .map_err(|e| format!("Database error: {}", e))?;

        Ok(())
    }

    pub async fn get_all_item_ids_for_user(&self, user_id: ObjectId) -> Vec<ObjectId> {
        let pipeline = vec![
            doc! { "$match": { "access_users": user_id } },
            doc! { "$unwind": "$order" },
            doc! { "$group": { "_id": "$order" } },
        ];

        let cursor = match self.collection.aggregate(pipeline).await {
            Ok(cursor) => cursor,
            Err(e) => {
                tracing::error!("Failed to aggregate shop items for user {}: {}", user_id, e);
                return vec![];
            }
        };

        let docs: Vec<mongodb::bson::Document> =
            cursor.try_collect().await.unwrap_or_else(|_| vec![]);

        docs.into_iter()
            .filter_map(|doc| doc.get("_id").and_then(|v| v.as_object_id()))
            .collect()
    }
}
