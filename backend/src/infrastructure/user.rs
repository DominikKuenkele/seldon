use crate::entities::user::User;
use mongodb::{
    Collection, Database,
    bson::{doc, oid::ObjectId},
};
use std::sync::Arc;

const USERS_COLLECTION: &str = "users";

pub struct Repository {
    collection: Collection<User>,
}

impl Repository {
    pub fn new(database: Arc<Database>) -> Self {
        Self {
            collection: database.collection(USERS_COLLECTION),
        }
    }

    pub async fn find_by_email(&self, email: &str) -> Option<User> {
        match self.collection.find_one(doc! {"email": email}).await {
            Ok(user) => user,
            Err(e) => {
                tracing::error!("Failed to query user by email '{}': {}", email, e);
                None
            }
        }
    }

    pub async fn create_user(&self, user: User) -> Result<ObjectId, String> {
        let result = self
            .collection
            .insert_one(&user)
            .await
            .map_err(|e| format!("Database error: {}", e))?;

        result
            .inserted_id
            .as_object_id()
            .ok_or_else(|| "Invalid ID returned".to_string())
    }
}
