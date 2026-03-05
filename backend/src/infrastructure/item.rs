use std::sync::Arc;

use mongodb::{
    Collection, Database,
    bson::{doc, oid::ObjectId},
};

use crate::entities::item::Item;
use futures::stream::TryStreamExt;
use std::cmp::Ordering;

const ITEMS_COLLECTION: &str = "items";

pub struct Repository {
    collection: Collection<Item>,
}

impl Repository {
    pub fn new(database: Arc<Database>) -> Self {
        Self {
            collection: database.collection(ITEMS_COLLECTION),
        }
    }

    pub async fn get_item(&self, id: ObjectId) -> Option<Item> {
        match self.collection.find_one(doc! {"_id": id}).await {
            Ok(item) => item,
            Err(e) => {
                tracing::error!("Failed to get item {}: {}", id, e);
                return None;
            }
        }
    }

    pub async fn save_item(&self, item: Item) -> Result<ObjectId, String> {
        let result = self
            .collection
            .insert_one(&item)
            .await
            .map_err(|e| format!("Database error: {}", e))?;

        result
            .inserted_id
            .as_object_id()
            .ok_or_else(|| "Invalid ID returned".to_string())
    }

    pub async fn find_or_create(&self, name: &str) -> Result<ObjectId, String> {
        let trimmed_name = name.trim();

        if let Some(item) = self
            .collection
            .find_one(doc! {"name": trimmed_name})
            .await
            .map_err(|e| format!("Database error: {}", e))?
        {
            return item.id.ok_or_else(|| "Item has no ID".to_string());
        }

        self.save_item(Item {
            id: None,
            name: trimmed_name.to_string(),
        })
        .await
    }

    pub async fn search_items_by_ids(&self, ids: Vec<ObjectId>, query: &str) -> Vec<Item> {
        if ids.is_empty() {
            return vec![];
        }

        let regex = format!(".*{}.*", regex::escape(query));

        let cursor = match self
            .collection
            .find(doc! {
                "_id": {"$in": ids},
                "name": {"$regex": regex, "$options": "i"}
            })
            .await
        {
            Ok(cursor) => cursor,
            Err(_) => return vec![],
        };

        let mut items = cursor.try_collect().await.unwrap_or_else(|_| vec![]);

        let query_lower = query.to_lowercase();
        items.sort_by(|a, b| {
            let a_name = a.name.to_lowercase();
            let b_name = b.name.to_lowercase();

            match (a_name == query_lower, b_name == query_lower) {
                (true, false) => return Ordering::Less,
                (false, true) => return Ordering::Greater,
                _ => {}
            }

            match (
                a_name.starts_with(&query_lower),
                b_name.starts_with(&query_lower),
            ) {
                (true, false) => return Ordering::Less,
                (false, true) => return Ordering::Greater,
                _ => {}
            }

            let len_cmp = a_name.len().cmp(&b_name.len());
            if len_cmp != Ordering::Equal {
                return len_cmp;
            }

            a_name.cmp(&b_name)
        });

        items
    }
}
