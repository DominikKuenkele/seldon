use crate::{
    entities::user::User,
    infrastructure::{session::SessionStore, user::Repository},
};
use bcrypt::{DEFAULT_COST, hash, verify};
use mongodb::bson::oid::ObjectId;
use std::sync::Arc;

pub struct Handler {
    user_repository: Arc<Repository>,
    session_store: Arc<SessionStore>,
}

#[derive(Debug)]
pub enum AuthError {
    InvalidCredentials,
    UserAlreadyExists,
    DatabaseError(String),
    HashError(String),
}

impl std::fmt::Display for AuthError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            AuthError::InvalidCredentials => write!(f, "Invalid email or password"),
            AuthError::UserAlreadyExists => write!(f, "User already exists"),
            AuthError::DatabaseError(e) => write!(f, "Database error: {}", e),
            AuthError::HashError(e) => write!(f, "Hash error: {}", e),
        }
    }
}

impl Handler {
    pub fn new(user_repository: Arc<Repository>, session_store: Arc<SessionStore>) -> Self {
        Self {
            user_repository,
            session_store,
        }
    }

    pub async fn register(&self, email: String, password: String) -> Result<String, AuthError> {
        if let Some(_) = self.user_repository.find_by_email(&email).await {
            return Err(AuthError::UserAlreadyExists);
        }

        let password_hash = hash(password.as_bytes(), DEFAULT_COST)
            .map_err(|e| AuthError::HashError(e.to_string()))?;

        let user = User::new(email.clone(), password_hash);
        let user_id = self
            .user_repository
            .create_user(user)
            .await
            .map_err(AuthError::DatabaseError)?;

        let session_id = self.session_store.create_session(user_id).await;

        Ok(session_id)
    }

    pub async fn login(&self, email: String, password: String) -> Result<String, AuthError> {
        let user = self
            .user_repository
            .find_by_email(&email)
            .await
            .ok_or(AuthError::InvalidCredentials)?;

        let valid = verify(password.as_bytes(), &user.password_hash)
            .map_err(|e| AuthError::HashError(e.to_string()))?;

        if !valid {
            return Err(AuthError::InvalidCredentials);
        }

        let user_id = user
            .id
            .ok_or_else(|| AuthError::DatabaseError("User has no ID".to_string()))?;
        let session_id = self.session_store.create_session(user_id).await;

        Ok(session_id)
    }

    pub async fn logout(&self, session_id: &str) -> bool {
        self.session_store.delete_session(session_id).await
    }

    pub async fn verify_session(&self, session_id: &str) -> Option<ObjectId> {
        self.session_store.get_session(session_id).await
    }
}
