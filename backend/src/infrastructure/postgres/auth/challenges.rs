use std::time::Duration;

use async_trait::async_trait;
use sqlx::AssertSqlSafe;
use uuid::Uuid;

use super::{PgAuthRepository, seconds};
use crate::{
    domain::{auth::ChallengeRepository, error::StorageError},
    entities::user::{EmailChange, LoginChallenge, PasswordReset, PendingRegistration},
};

type PendingRegistrationRow = (
    Uuid,
    String,
    String,
    bool,
    Option<String>,
    Option<Vec<u8>>,
    Option<Uuid>,
    String,
    i32,
);

#[async_trait]
impl ChallengeRepository for PgAuthRepository {
    #[tracing::instrument(skip_all, name = "db.auth.create_pending_registration")]
    async fn create_pending_registration(
        &self,
        registration: &PendingRegistration,
        ttl: Duration,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO pending_registrations \
             (id, user_id, email, email_code_hash, guest_user_id, device_name, expires_at) \
             VALUES ($1, $2, $3, $4, $5, $6, NOW() + make_interval(secs => $7))",
        )
        .bind(registration.id)
        .bind(registration.user_id)
        .bind(&registration.email)
        .bind(&registration.email_code_hash)
        .bind(registration.guest_user_id)
        .bind(&registration.device_name)
        .bind(seconds(ttl))
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.pending_registration")]
    async fn pending_registration(
        &self,
        id: Uuid,
    ) -> Result<Option<PendingRegistration>, StorageError> {
        let row: Option<PendingRegistrationRow> = sqlx::query_as(
            "SELECT user_id, email, email_code_hash, email_confirmed, password_hash, totp_secret, \
             guest_user_id, device_name, attempts \
             FROM pending_registrations WHERE id = $1 AND expires_at > NOW()",
        )
        .bind(id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(row.map(
            |(
                user_id,
                email,
                email_code_hash,
                email_confirmed,
                password_hash,
                totp_secret,
                guest_user_id,
                device_name,
                attempts,
            )| PendingRegistration {
                id,
                user_id,
                email,
                email_code_hash,
                email_confirmed,
                password_hash,
                totp_secret,
                guest_user_id,
                device_name,
                attempts,
            },
        ))
    }

    #[tracing::instrument(skip_all, name = "db.auth.confirm_registration_email")]
    async fn confirm_registration_email(
        &self,
        id: Uuid,
        password_hash: Option<&str>,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "UPDATE pending_registrations SET email_confirmed = TRUE, password_hash = $2 \
             WHERE id = $1",
        )
        .bind(id)
        .bind(password_hash)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.set_registration_totp")]
    async fn set_registration_totp(&self, id: Uuid, secret: &[u8]) -> Result<(), StorageError> {
        sqlx::query("UPDATE pending_registrations SET totp_secret = $2 WHERE id = $1")
            .bind(id)
            .bind(secret)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.count_registration_attempt")]
    async fn count_registration_attempt(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("UPDATE pending_registrations SET attempts = attempts + 1 WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.create_login_challenge")]
    async fn create_login_challenge(
        &self,
        challenge: &LoginChallenge,
        ttl: Duration,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO login_challenges (id, user_id, guest_user_id, device_name, expires_at) \
             VALUES ($1, $2, $3, $4, NOW() + make_interval(secs => $5))",
        )
        .bind(challenge.id)
        .bind(challenge.user_id)
        .bind(challenge.guest_user_id)
        .bind(&challenge.device_name)
        .bind(seconds(ttl))
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.login_challenge")]
    async fn login_challenge(&self, id: Uuid) -> Result<Option<LoginChallenge>, StorageError> {
        let row: Option<(Uuid, Option<Uuid>, String, i32)> = sqlx::query_as(
            "SELECT user_id, guest_user_id, device_name, attempts FROM login_challenges \
             WHERE id = $1 AND expires_at > NOW()",
        )
        .bind(id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(row.map(
            |(user_id, guest_user_id, device_name, attempts)| LoginChallenge {
                id,
                user_id,
                guest_user_id,
                device_name,
                attempts,
            },
        ))
    }

    #[tracing::instrument(skip_all, name = "db.auth.count_login_attempt")]
    async fn count_login_attempt(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("UPDATE login_challenges SET attempts = attempts + 1 WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.delete_login_challenge")]
    async fn delete_login_challenge(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("DELETE FROM login_challenges WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.create_password_reset")]
    async fn create_password_reset(
        &self,
        reset: &PasswordReset,
        ttl: Duration,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO password_resets (id, user_id, email_code_hash, expires_at) \
             VALUES ($1, $2, $3, NOW() + make_interval(secs => $4))",
        )
        .bind(reset.id)
        .bind(reset.user_id)
        .bind(&reset.email_code_hash)
        .bind(seconds(ttl))
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.password_reset")]
    async fn password_reset(&self, id: Uuid) -> Result<Option<PasswordReset>, StorageError> {
        let row: Option<(Option<Uuid>, String, i32)> = sqlx::query_as(
            "SELECT user_id, email_code_hash, attempts FROM password_resets \
             WHERE id = $1 AND expires_at > NOW()",
        )
        .bind(id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(
            row.map(|(user_id, email_code_hash, attempts)| PasswordReset {
                id,
                user_id,
                email_code_hash,
                attempts,
            }),
        )
    }

    #[tracing::instrument(skip_all, name = "db.auth.count_password_reset_attempt")]
    async fn count_password_reset_attempt(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("UPDATE password_resets SET attempts = attempts + 1 WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.delete_password_reset")]
    async fn delete_password_reset(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("DELETE FROM password_resets WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.create_email_change")]
    async fn create_email_change(
        &self,
        change: &EmailChange,
        ttl: Duration,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO email_changes (id, user_id, email, email_code_hash, expires_at) \
             VALUES ($1, $2, $3, $4, NOW() + make_interval(secs => $5))",
        )
        .bind(change.id)
        .bind(change.user_id)
        .bind(&change.email)
        .bind(&change.email_code_hash)
        .bind(seconds(ttl))
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.email_change")]
    async fn email_change(&self, id: Uuid) -> Result<Option<EmailChange>, StorageError> {
        let row: Option<(Uuid, String, String, i32)> = sqlx::query_as(
            "SELECT user_id, email, email_code_hash, attempts FROM email_changes \
             WHERE id = $1 AND expires_at > NOW()",
        )
        .bind(id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(
            row.map(|(user_id, email, email_code_hash, attempts)| EmailChange {
                id,
                user_id,
                email,
                email_code_hash,
                attempts,
            }),
        )
    }

    #[tracing::instrument(skip_all, name = "db.auth.count_email_change_attempt")]
    async fn count_email_change_attempt(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("UPDATE email_changes SET attempts = attempts + 1 WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.delete_email_change")]
    async fn delete_email_change(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("DELETE FROM email_changes WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.delete_expired")]
    async fn delete_expired(&self) -> Result<u64, StorageError> {
        let mut deleted = 0;
        for table in [
            "pending_registrations",
            "login_challenges",
            "password_resets",
            "email_changes",
            "passkey_ceremonies",
        ] {
            deleted += sqlx::query(AssertSqlSafe(format!(
                "DELETE FROM {table} WHERE expires_at <= NOW()"
            )))
            .execute(&self.pool)
            .await?
            .rows_affected();
        }
        Ok(deleted)
    }
}
