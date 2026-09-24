use async_trait::async_trait;
use sqlx::PgPool;
use uuid::Uuid;

use crate::{
    domain::{auth::AuthRepository, error::StorageError},
    entities::user::{Credentials, SessionUser, UserProfile},
};

pub struct PgAuthRepository {
    pool: PgPool,
}

impl PgAuthRepository {
    pub fn new(pool: PgPool) -> Self {
        Self { pool }
    }
}

#[async_trait]
impl AuthRepository for PgAuthRepository {
    async fn create_user(
        &self,
        user_id: Uuid,
        email: &str,
        password_hash: &str,
    ) -> Result<bool, StorageError> {
        let inserted = sqlx::query(
            "INSERT INTO users (id, email, password_hash) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING",
        )
        .bind(user_id)
        .bind(email)
        .bind(password_hash)
        .execute(&self.pool)
        .await?;
        Ok(inserted.rows_affected() == 1)
    }

    async fn find_credentials(&self, email: &str) -> Result<Option<Credentials>, StorageError> {
        let row: Option<(Uuid, String)> =
            sqlx::query_as("SELECT id, password_hash FROM users WHERE email = $1")
                .bind(email)
                .fetch_optional(&self.pool)
                .await?;
        Ok(row.map(|(user_id, password_hash)| Credentials {
            user_id,
            password_hash,
        }))
    }

    async fn profile(&self, user_id: Uuid) -> Result<Option<UserProfile>, StorageError> {
        let row: Option<(String, bool, Option<String>)> =
            sqlx::query_as("SELECT email, is_debug, language FROM users WHERE id = $1")
                .bind(user_id)
                .fetch_optional(&self.pool)
                .await?;
        Ok(row.map(|(email, is_debug, language)| UserProfile {
            user_id,
            email,
            is_debug,
            language,
        }))
    }

    async fn create_session(
        &self,
        session_id: &str,
        user_id: Uuid,
        ttl_seconds: i64,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO sessions (id, user_id, expires_at) \
             VALUES ($1, $2, NOW() + ($3 * INTERVAL '1 second'))",
        )
        .bind(session_id)
        .bind(user_id)
        .bind(ttl_seconds)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    async fn delete_expired_session(&self, session_id: &str) -> Result<bool, StorageError> {
        let deleted = sqlx::query("DELETE FROM sessions WHERE id = $1 AND expires_at <= NOW()")
            .bind(session_id)
            .execute(&self.pool)
            .await?;
        Ok(deleted.rows_affected() > 0)
    }

    async fn find_session_user(
        &self,
        session_id: &str,
    ) -> Result<Option<SessionUser>, StorageError> {
        let row: Option<(Uuid, bool)> = sqlx::query_as(
            "SELECT s.user_id, u.is_debug FROM sessions s JOIN users u ON u.id = s.user_id \
             WHERE s.id = $1 AND s.expires_at > NOW()",
        )
        .bind(session_id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(row.map(|(user_id, is_debug)| SessionUser { user_id, is_debug }))
    }

    async fn delete_session(&self, session_id: &str) -> Result<bool, StorageError> {
        let deleted = sqlx::query("DELETE FROM sessions WHERE id = $1")
            .bind(session_id)
            .execute(&self.pool)
            .await?;
        Ok(deleted.rows_affected() == 1)
    }

    async fn set_language(
        &self,
        user_id: Uuid,
        language: Option<&str>,
    ) -> Result<(), StorageError> {
        sqlx::query("UPDATE users SET language = $2 WHERE id = $1")
            .bind(user_id)
            .bind(language)
            .execute(&self.pool)
            .await?;
        Ok(())
    }
}
