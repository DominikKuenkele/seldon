use std::sync::Arc;

use async_trait::async_trait;
use bcrypt::{DEFAULT_COST, hash, verify};
use uuid::Uuid;

use crate::{
    domain::error::StorageError,
    entities::user::{Credentials, SessionUser, UserProfile},
};

#[async_trait]
pub trait AuthRepository: Send + Sync {
    /// `false` if a user with this email already exists.
    async fn create_user(
        &self,
        user_id: Uuid,
        email: &str,
        password_hash: &str,
    ) -> Result<bool, StorageError>;
    async fn find_credentials(&self, email: &str) -> Result<Option<Credentials>, StorageError>;
    async fn profile(&self, user_id: Uuid) -> Result<Option<UserProfile>, StorageError>;
    async fn create_session(
        &self,
        session_id: &str,
        user_id: Uuid,
        ttl_seconds: i64,
    ) -> Result<(), StorageError>;
    /// Deletes the session if it has expired; `true` if one was deleted.
    async fn delete_expired_session(&self, session_id: &str) -> Result<bool, StorageError>;
    /// The user behind a session that hasn't expired yet.
    async fn find_session_user(
        &self,
        session_id: &str,
    ) -> Result<Option<SessionUser>, StorageError>;
    /// `true` if a session was deleted.
    async fn delete_session(&self, session_id: &str) -> Result<bool, StorageError>;
}

pub struct Handler {
    repository: Arc<dyn AuthRepository>,
    session_ttl_seconds: i64,
}

#[derive(Debug)]
pub enum AuthError {
    InvalidCredentials,
    UserAlreadyExists,
    Storage(StorageError),
    Password(bcrypt::BcryptError),
}

impl From<StorageError> for AuthError {
    fn from(error: StorageError) -> Self {
        Self::Storage(error)
    }
}

impl std::fmt::Display for AuthError {
    fn fmt(&self, formatter: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::InvalidCredentials => write!(formatter, "Invalid email or password"),
            Self::UserAlreadyExists => write!(formatter, "User already exists"),
            Self::Storage(_) => write!(formatter, "Authentication storage failure"),
            Self::Password(_) => write!(formatter, "Password processing failure"),
        }
    }
}

impl Handler {
    pub fn new(repository: Arc<dyn AuthRepository>, session_ttl_seconds: i64) -> Self {
        Self {
            repository,
            session_ttl_seconds,
        }
    }

    pub async fn register(&self, email: &str, password: &str) -> Result<String, AuthError> {
        let password_hash = hash(password, DEFAULT_COST).map_err(AuthError::Password)?;
        let user_id = Uuid::new_v4();
        let created = self
            .repository
            .create_user(user_id, &normalize_email(email), &password_hash)
            .await?;
        if !created {
            return Err(AuthError::UserAlreadyExists);
        }
        self.create_session(user_id).await
    }

    pub async fn login(&self, email: &str, password: &str) -> Result<String, AuthError> {
        let credentials = self
            .repository
            .find_credentials(&normalize_email(email))
            .await?
            .ok_or(AuthError::InvalidCredentials)?;
        if !verify(password, &credentials.password_hash).map_err(AuthError::Password)? {
            return Err(AuthError::InvalidCredentials);
        }
        self.create_session(credentials.user_id).await
    }

    /// `None` for an unknown or expired session; an expired one is removed
    /// on the way.
    pub async fn verify_session(&self, session_id: &str) -> Result<Option<SessionUser>, AuthError> {
        if self.repository.delete_expired_session(session_id).await? {
            return Ok(None);
        }
        Ok(self.repository.find_session_user(session_id).await?)
    }

    pub async fn logout(&self, session_id: &str) -> Result<bool, AuthError> {
        Ok(self.repository.delete_session(session_id).await?)
    }

    pub async fn profile(&self, user_id: Uuid) -> Result<Option<UserProfile>, AuthError> {
        Ok(self.repository.profile(user_id).await?)
    }

    async fn create_session(&self, user_id: Uuid) -> Result<String, AuthError> {
        let session_id = Uuid::new_v4().to_string();
        self.repository
            .create_session(&session_id, user_id, self.session_ttl_seconds)
            .await?;
        Ok(session_id)
    }
}

pub(crate) fn normalize_email(email: &str) -> String {
    email.trim().to_lowercase()
}
