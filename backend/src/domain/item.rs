use std::sync::Arc;

use mongodb::bson::oid::ObjectId;

use crate::{entities::item::Item, infrastructure::item::Repository};

pub struct Handler {
    repository: Arc<Repository>,
}

impl Handler {
    pub fn new(repository: Arc<Repository>) -> Self {
        Self { repository }
    }

    pub async fn search_item(&self, query: &str) -> Vec<Item> {
        self.repository.search_item(query).await
    }

    pub async fn get_item(&self, id: ObjectId) -> Option<Item> {
        self.repository.get_item(id).await
    }

    pub async fn save_item(&self, item: Item) -> Result<ObjectId, String> {
        self.repository.save_item(item).await
    }
}
