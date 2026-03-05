use mongodb::bson::oid::ObjectId;
use mongodb::options::IndexOptions;
use mongodb::{Collection, Database, IndexModel, bson::doc};
use serde::{Deserialize, Serialize};
use std::sync::Arc;

const SESSIONS_COLLECTION: &str = "sessions";

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Session {
    #[serde(rename = "_id")]
    pub session_id: String,
    pub user_id: ObjectId,
    pub created_at: i64,
}

pub struct SessionStore {
    collection: Collection<Session>,
    ttl_seconds: i64,
}

impl SessionStore {
    pub fn new(database: Arc<Database>, ttl_seconds: i64) -> Self {
        let collection: Collection<Session> = database.collection(SESSIONS_COLLECTION);

        let ttl_seconds_u64 = ttl_seconds.max(0) as u64;
        tokio::spawn({
            let collection = collection.clone();
            async move {
                let index = IndexModel::builder()
                    .keys(doc! {"created_at": 1})
                    .options(
                        IndexOptions::builder()
                            .expire_after(std::time::Duration::from_secs(ttl_seconds_u64))
                            .build(),
                    )
                    .build();

                if let Err(e) = collection.create_index(index).await {
                    tracing::warn!("Failed to create TTL index on sessions collection: {}", e);
                }
            }
        });

        Self {
            collection,
            ttl_seconds,
        }
    }

    pub async fn create_session(&self, user_id: ObjectId) -> String {
        let session_id: String = (0..32)
            .map(|_| {
                let idx = rand::random::<u8>() % 62;
                match idx {
                    0..=9 => (b'0' + idx) as char,
                    10..=35 => (b'a' + idx - 10) as char,
                    36..=61 => (b'A' + idx - 36) as char,
                    _ => unreachable!(),
                }
            })
            .collect();

        let session = Session {
            session_id: session_id.clone(),
            user_id,
            created_at: chrono::Utc::now().timestamp(),
        };

        if let Err(e) = self.collection.insert_one(&session).await {
            tracing::error!("Failed to create session for user {}: {}", user_id, e);
        }

        session_id
    }

    pub async fn get_session(&self, session_id: &str) -> Option<ObjectId> {
        let session = match self.collection.find_one(doc! {"_id": session_id}).await {
            Ok(session) => session?,
            Err(e) => {
                tracing::error!("Failed to get session '{}': {}", session_id, e);
                return None;
            }
        };

        let now = chrono::Utc::now().timestamp();
        let age = now - session.created_at;

        if age > self.ttl_seconds {
            if let Err(e) = self.collection.delete_one(doc! {"_id": session_id}).await {
                tracing::error!("Failed to delete expired session '{}': {}", session_id, e);
            }
            return None;
        }

        Some(session.user_id)
    }

    pub async fn delete_session(&self, session_id: &str) -> bool {
        match self.collection.delete_one(doc! {"_id": session_id}).await {
            Ok(result) => result.deleted_count > 0,
            Err(e) => {
                tracing::error!("Failed to delete session '{}': {}", session_id, e);
                false
            }
        }
    }
}
