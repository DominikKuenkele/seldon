use std::time::Duration;

use async_trait::async_trait;
use uuid::Uuid;

use super::{PgAuthRepository, seconds};
use crate::{
    domain::{auth::SessionRepository, error::StorageError},
    entities::{
        client::Client,
        user::{DeviceSession, SessionUser},
    },
    infrastructure::postgres::enums::{ClientPlatformColumn, UserKindColumn},
};

#[async_trait]
impl SessionRepository for PgAuthRepository {
    #[tracing::instrument(skip_all, name = "db.auth.create_session")]
    async fn create_session(
        &self,
        session_id: Uuid,
        token_hash: &[u8],
        user_id: Uuid,
        device_name: &str,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO sessions (id, token_hash, user_id, device_name) VALUES ($1, $2, $3, $4)",
        )
        .bind(session_id)
        .bind(token_hash)
        .bind(user_id)
        .bind(device_name)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.use_session")]
    async fn use_session(
        &self,
        token_hash: &[u8],
        idle_timeout: Duration,
        client: Option<Client>,
    ) -> Result<Option<SessionUser>, StorageError> {
        let row: Option<(Uuid, Uuid, UserKindColumn, bool)> = sqlx::query_as(
            "UPDATE sessions s SET last_used_at = NOW(), \
             client_platform = COALESCE($3, s.client_platform), \
             app_version = COALESCE($4, s.app_version) \
             FROM users u \
             WHERE s.token_hash = $1 AND u.id = s.user_id \
             AND s.last_used_at > NOW() - make_interval(secs => $2) \
             RETURNING s.id, u.id, u.kind, u.is_debug",
        )
        .bind(token_hash)
        .bind(seconds(idle_timeout))
        .bind(client.map(|client| ClientPlatformColumn::from(client.platform)))
        .bind(client.map(|client| client.version.to_string()))
        .fetch_optional(&self.pool)
        .await?;
        Ok(
            row.map(|(session_id, user_id, kind, is_debug)| SessionUser {
                user_id,
                session_id,
                kind: kind.into(),
                is_debug,
            }),
        )
    }

    #[tracing::instrument(skip_all, name = "db.auth.sessions")]
    async fn sessions(&self, user_id: Uuid) -> Result<Vec<DeviceSession>, StorageError> {
        let rows: Vec<(Uuid, String, i64, i64)> = sqlx::query_as(
            "SELECT id, device_name, \
             (EXTRACT(EPOCH FROM created_at) * 1000)::BIGINT, \
             (EXTRACT(EPOCH FROM last_used_at) * 1000)::BIGINT \
             FROM sessions WHERE user_id = $1 ORDER BY last_used_at DESC",
        )
        .bind(user_id)
        .fetch_all(&self.pool)
        .await?;
        Ok(rows
            .into_iter()
            .map(
                |(id, device_name, created_at_ms, last_used_at_ms)| DeviceSession {
                    id,
                    device_name,
                    created_at_ms,
                    last_used_at_ms,
                },
            )
            .collect())
    }

    #[tracing::instrument(skip_all, name = "db.auth.delete_session")]
    async fn delete_session(&self, user_id: Uuid, session_id: Uuid) -> Result<bool, StorageError> {
        let deleted = sqlx::query("DELETE FROM sessions WHERE id = $1 AND user_id = $2")
            .bind(session_id)
            .bind(user_id)
            .execute(&self.pool)
            .await?;
        Ok(deleted.rows_affected() == 1)
    }

    #[tracing::instrument(skip_all, name = "db.auth.delete_sessions_except")]
    async fn delete_sessions_except(
        &self,
        user_id: Uuid,
        keep: Option<Uuid>,
    ) -> Result<(), StorageError> {
        sqlx::query("DELETE FROM sessions WHERE user_id = $1 AND id IS DISTINCT FROM $2")
            .bind(user_id)
            .bind(keep)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.delete_idle_sessions")]
    async fn delete_idle_sessions(&self, idle_timeout: Duration) -> Result<u64, StorageError> {
        let deleted = sqlx::query(
            "DELETE FROM sessions WHERE last_used_at <= NOW() - make_interval(secs => $1)",
        )
        .bind(seconds(idle_timeout))
        .execute(&self.pool)
        .await?;
        Ok(deleted.rows_affected())
    }
}
