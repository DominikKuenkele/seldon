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

    pub async fn search_item(&self, query: &str) -> Vec<Item> {
        let regex = format!(".*{}.*", regex::escape(query));

        let cursor = match self
            .collection
            .find(doc! {"name": {"$regex": regex, "$options": "i"}})
            .await
        {
            Ok(cursor) => cursor,
            Err(_) => return vec![],
        };

        let mut items = cursor.try_collect().await.unwrap_or_else(|_| vec![]);

        let query = query.to_lowercase();
        items.sort_by(|a, b| {
            let a = a.name.to_lowercase();
            let b = b.name.to_lowercase();

            match (a == query, b == query) {
                (true, false) => return Ordering::Less,
                (false, true) => return Ordering::Greater,
                _ => {}
            }

            match (a.starts_with(&query), b.starts_with(&query)) {
                (true, false) => return Ordering::Less,
                (false, true) => return Ordering::Greater,
                _ => {}
            }

            let len_cmp = a.len().cmp(&b.len());
            if len_cmp != Ordering::Equal {
                return len_cmp;
            }

            a.cmp(&b)
        });

        items
    }

    pub async fn get_item(&self, id: ObjectId) -> Option<Item> {
        match self.collection.find_one(doc! {"_id": id}).await {
            Ok(item) => item,
            Err(e) => {
                eprintln!("Failed to read db: {}", e);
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
}
