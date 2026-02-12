use std::sync::Arc;

use mongodb::{
    Collection, Database,
    bson::{doc, oid::ObjectId},
};

use crate::entities::shop::Shop;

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

    pub async fn get_shop(&self, shop_id: ObjectId) -> Option<Shop> {
        match self.collection.find_one(doc! {"_id": shop_id}).await {
            Ok(item) => item,
            Err(e) => {
                eprintln!("Failed to read db: {}", e);
                return None;
            }
        }
    }

    pub async fn update_layout(
        &self,
        shop_id: ObjectId,
        item: ObjectId,
        prev_item: Option<ObjectId>,
    ) -> Result<(), String> {
        let path = match prev_item {
            Some(prev_item) => format!("layout.{}.{}", item, prev_item),
            None => format!("layout.{}.{}", item, START_NODE),
        };

        let result = self
            .collection
            .update_one(doc! { "_id": shop_id }, doc! { "$inc": { path: 1 } })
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
    ) -> Result<(), String> {
        self.collection
            .update_one(doc! { "_id": shop_id }, doc! { "$set": {"order": order } })
            .await
            .map_err(|e| format!("Database error: {}", e))?;

        Ok(())
    }
}
