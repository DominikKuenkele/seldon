use mongodb::{
    Collection, Database,
    bson::{doc, oid::ObjectId},
};

use crate::entities::item::Item;

const ITEMS_COLLECTION: &str = "items";

pub struct Repository {
    collection: Collection<Item>,
}

impl Repository {
    pub fn new(database: Database) -> Self {
        Self {
            collection: database.collection(ITEMS_COLLECTION),
        }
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
