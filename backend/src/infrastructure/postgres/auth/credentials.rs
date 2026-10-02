use async_trait::async_trait;
use uuid::Uuid;

use super::PgAuthRepository;
use crate::{
    domain::{auth::CredentialRepository, error::StorageError},
    entities::user::{CredentialRemoval, PasswordLogin, RemovalOutcome, TotpSecret, WaysIn},
};

#[async_trait]
impl CredentialRepository for PgAuthRepository {
    #[tracing::instrument(skip_all, name = "db.auth.password_login")]
    async fn password_login(&self, email: &str) -> Result<Option<PasswordLogin>, StorageError> {
        let row: Option<(Uuid, String)> = sqlx::query_as(
            "SELECT u.id, p.password_hash FROM users u \
             JOIN password_credentials p ON p.user_id = u.id \
             WHERE u.kind = 'direct' AND u.email = $1",
        )
        .bind(email)
        .fetch_optional(&self.pool)
        .await?;
        Ok(row.map(|(user_id, password_hash)| PasswordLogin {
            user_id,
            password_hash,
        }))
    }

    #[tracing::instrument(skip_all, name = "db.auth.password_hash")]
    async fn password_hash(&self, user_id: Uuid) -> Result<Option<String>, StorageError> {
        Ok(
            sqlx::query_scalar("SELECT password_hash FROM password_credentials WHERE user_id = $1")
                .bind(user_id)
                .fetch_optional(&self.pool)
                .await?,
        )
    }

    #[tracing::instrument(skip_all, name = "db.auth.set_password")]
    async fn set_password(&self, user_id: Uuid, password_hash: &str) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO password_credentials (user_id, password_hash) VALUES ($1, $2) \
             ON CONFLICT (user_id) DO UPDATE SET password_hash = EXCLUDED.password_hash",
        )
        .bind(user_id)
        .bind(password_hash)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.totp")]
    async fn totp(&self, user_id: Uuid) -> Result<Option<TotpSecret>, StorageError> {
        let row: Option<(Option<Vec<u8>>, Option<Vec<u8>>)> = sqlx::query_as(
            "SELECT secret, pending_secret FROM totp_credentials WHERE user_id = $1",
        )
        .bind(user_id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(row.map(|(secret, pending_secret)| TotpSecret {
            secret,
            pending_secret,
        }))
    }

    #[tracing::instrument(skip_all, name = "db.auth.set_totp")]
    async fn set_totp(
        &self,
        user_id: Uuid,
        secret: &[u8],
        used_step: u64,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO totp_credentials (user_id, secret, last_used_step) VALUES ($1, $2, $3) \
             ON CONFLICT (user_id) DO UPDATE SET secret = EXCLUDED.secret, \
             pending_secret = NULL, last_used_step = EXCLUDED.last_used_step",
        )
        .bind(user_id)
        .bind(secret)
        .bind(used_step.cast_signed())
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.set_pending_totp")]
    async fn set_pending_totp(&self, user_id: Uuid, secret: &[u8]) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO totp_credentials (user_id, pending_secret) VALUES ($1, $2) \
             ON CONFLICT (user_id) DO UPDATE SET pending_secret = EXCLUDED.pending_secret",
        )
        .bind(user_id)
        .bind(secret)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.remove_credential")]
    async fn remove_credential(
        &self,
        user_id: Uuid,
        removal: CredentialRemoval,
        still_allowed: for<'a> fn(&'a WaysIn) -> bool,
    ) -> Result<RemovalOutcome, StorageError> {
        let mut transaction = self.pool.begin().await?;
        sqlx::query("SELECT 1 FROM users WHERE id = $1 FOR UPDATE")
            .bind(user_id)
            .execute(&mut *transaction)
            .await?;
        let (password, authenticator, passkeys): (bool, bool, i64) = sqlx::query_as(
            "SELECT \
             EXISTS (SELECT 1 FROM password_credentials WHERE user_id = $1), \
             EXISTS (SELECT 1 FROM totp_credentials WHERE user_id = $1 AND secret IS NOT NULL), \
             (SELECT COUNT(*) FROM passkeys WHERE user_id = $1)",
        )
        .bind(user_id)
        .fetch_one(&mut *transaction)
        .await?;
        let current = WaysIn {
            password,
            authenticator,
            passkeys: usize::try_from(passkeys).unwrap_or_default(),
        };

        let (remaining, delete) = match removal {
            CredentialRemoval::Password if password => (
                WaysIn {
                    password: false,
                    ..current
                },
                sqlx::query("DELETE FROM password_credentials WHERE user_id = $1").bind(user_id),
            ),
            CredentialRemoval::Authenticator if authenticator => (
                WaysIn {
                    authenticator: false,
                    ..current
                },
                sqlx::query("DELETE FROM totp_credentials WHERE user_id = $1").bind(user_id),
            ),
            CredentialRemoval::Passkey(id) => {
                let owned: bool = sqlx::query_scalar(
                    "SELECT EXISTS (SELECT 1 FROM passkeys WHERE id = $1 AND user_id = $2)",
                )
                .bind(id)
                .bind(user_id)
                .fetch_one(&mut *transaction)
                .await?;
                if !owned {
                    return Ok(RemovalOutcome::NotFound);
                }
                (
                    WaysIn {
                        passkeys: current.passkeys - 1,
                        ..current
                    },
                    sqlx::query("DELETE FROM passkeys WHERE id = $1").bind(id),
                )
            }
            _ => return Ok(RemovalOutcome::NotFound),
        };
        if !still_allowed(&remaining) {
            return Ok(RemovalOutcome::WouldLockOut);
        }
        delete.execute(&mut *transaction).await?;
        transaction.commit().await?;
        Ok(RemovalOutcome::Removed)
    }

    #[tracing::instrument(skip_all, name = "db.auth.use_totp_step")]
    async fn use_totp_step(&self, user_id: Uuid, step: u64) -> Result<bool, StorageError> {
        let updated = sqlx::query(
            "UPDATE totp_credentials SET last_used_step = $2 \
             WHERE user_id = $1 AND (last_used_step IS NULL OR last_used_step < $2)",
        )
        .bind(user_id)
        .bind(step.cast_signed())
        .execute(&self.pool)
        .await?;
        Ok(updated.rows_affected() == 1)
    }

    #[tracing::instrument(skip_all, name = "db.auth.replace_recovery_codes")]
    async fn replace_recovery_codes(
        &self,
        user_id: Uuid,
        code_hashes: &[String],
    ) -> Result<(), StorageError> {
        let mut transaction = self.pool.begin().await?;
        sqlx::query("DELETE FROM recovery_codes WHERE user_id = $1")
            .bind(user_id)
            .execute(&mut *transaction)
            .await?;
        sqlx::query(
            "INSERT INTO recovery_codes (user_id, code_hash) \
             SELECT $1, code_hash FROM UNNEST($2::TEXT[]) AS code_hash",
        )
        .bind(user_id)
        .bind(code_hashes)
        .execute(&mut *transaction)
        .await?;
        transaction.commit().await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.use_recovery_code")]
    async fn use_recovery_code(
        &self,
        user_id: Uuid,
        code_hash: &str,
    ) -> Result<bool, StorageError> {
        let deleted =
            sqlx::query("DELETE FROM recovery_codes WHERE user_id = $1 AND code_hash = $2")
                .bind(user_id)
                .bind(code_hash)
                .execute(&self.pool)
                .await?;
        Ok(deleted.rows_affected() == 1)
    }
}
