use std::sync::Arc;

use async_trait::async_trait;
use bcrypt::{DEFAULT_COST, hash, verify};
use uuid::Uuid;

use crate::{
    domain::{
        error::StorageError,
        notification::{ChangeNotifier, UserEvent},
    },
    entities::user::{Credentials, SessionUser, UserProfile},
};

#[async_trait]
pub trait AuthRepository: Send + Sync {
    async fn create_user(
        &self,
        user_id: Uuid,
        email: &str,
        password_hash: &str,
    ) -> Result<bool, StorageError>;
    async fn find_credentials(&self, email: &str) -> Result<Option<Credentials>, StorageError>;
    async fn profile(&self, user_id: Uuid) -> Result<Option<UserProfile>, StorageError>;
    async fn set_language(&self, user_id: Uuid, language: Option<&str>)
    -> Result<(), StorageError>;
    async fn create_session(
        &self,
        session_id: &str,
        user_id: Uuid,
        ttl_seconds: i64,
    ) -> Result<(), StorageError>;
    async fn delete_expired_session(&self, session_id: &str) -> Result<bool, StorageError>;
    async fn find_session_user(
        &self,
        session_id: &str,
    ) -> Result<Option<SessionUser>, StorageError>;
    async fn delete_session(&self, session_id: &str) -> Result<bool, StorageError>;
}

pub struct Handler {
    repository: Arc<dyn AuthRepository>,
    notifier: Arc<dyn ChangeNotifier>,
    session_ttl_seconds: i64,
}

#[derive(Debug)]
pub enum AuthError {
    InvalidCredentials,
    UserAlreadyExists,
    InvalidLanguage,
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
            Self::InvalidLanguage => write!(formatter, "Invalid language tag"),
            Self::Storage(_) => write!(formatter, "Authentication storage failure"),
            Self::Password(_) => write!(formatter, "Password processing failure"),
        }
    }
}

impl Handler {
    pub fn new(
        repository: Arc<dyn AuthRepository>,
        notifier: Arc<dyn ChangeNotifier>,
        session_ttl_seconds: i64,
    ) -> Self {
        Self {
            repository,
            notifier,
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

    /// `None` follows the device's language.
    pub async fn set_language(
        &self,
        user_id: Uuid,
        language: Option<&str>,
    ) -> Result<(), AuthError> {
        if language.is_some_and(|tag| !is_language_tag(tag)) {
            return Err(AuthError::InvalidLanguage);
        }
        self.repository.set_language(user_id, language).await?;
        self.notifier.publish(user_id, UserEvent::ProfileChanged);
        Ok(())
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

/// Only a sanity check: which languages exist is up to the clients.
fn is_language_tag(tag: &str) -> bool {
    let mut parts = tag.split('-');
    let language = parts.next().unwrap_or_default();
    let region = parts.next();
    (2..=3).contains(&language.len())
        && language.bytes().all(|b| b.is_ascii_lowercase())
        && region.is_none_or(|r| r.len() == 2 && r.bytes().all(|b| b.is_ascii_uppercase()))
        && parts.next().is_none()
}

#[cfg(test)]
mod tests {
    use super::is_language_tag;

    #[test]
    fn accepts_plain_and_regional_language_tags() {
        for tag in ["en", "de", "gsw", "de-AT", "pt-BR"] {
            assert!(is_language_tag(tag), "{tag}");
        }
    }

    #[test]
    fn rejects_anything_else() {
        for tag in [
            "", "e", "english", "DE", "de-at", "de-AT-x", "de_AT", "<script>",
        ] {
            assert!(!is_language_tag(tag), "{tag}");
        }
    }
}
