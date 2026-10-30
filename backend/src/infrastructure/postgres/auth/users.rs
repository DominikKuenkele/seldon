use async_trait::async_trait;
use uuid::Uuid;

use super::{PgAuthRepository, insert_passkey, is_unique_violation};
use crate::{
    domain::{auth::UserRepository, error::StorageError},
    entities::user::{NewDirectAccount, UserKind, UserProfile},
    infrastructure::postgres::enums::UserKindColumn,
};

#[async_trait]
impl UserRepository for PgAuthRepository {
    #[tracing::instrument(skip_all, name = "db.auth.create_user")]
    async fn create_user(
        &self,
        user_id: Uuid,
        kind: UserKind,
        email: Option<&str>,
        email_verified: bool,
    ) -> Result<bool, StorageError> {
        let inserted = sqlx::query(
            "INSERT INTO users (id, kind, email, email_verified) VALUES ($1, $2, $3, $4) \
             ON CONFLICT DO NOTHING",
        )
        .bind(user_id)
        .bind(UserKindColumn::from(kind))
        .bind(email)
        .bind(email_verified)
        .execute(&self.pool)
        .await?;
        Ok(inserted.rows_affected() == 1)
    }

    #[tracing::instrument(skip_all, name = "db.auth.upgrade_guest")]
    async fn upgrade_guest(
        &self,
        user_id: Uuid,
        kind: UserKind,
        email: Option<&str>,
        email_verified: bool,
    ) -> Result<bool, StorageError> {
        let updated = sqlx::query(
            "UPDATE users SET kind = $2, email = $3, email_verified = $4 \
             WHERE id = $1 AND kind = 'anonymous'",
        )
        .bind(user_id)
        .bind(UserKindColumn::from(kind))
        .bind(email)
        .bind(email_verified)
        .execute(&self.pool)
        .await;
        match updated {
            Ok(updated) => Ok(updated.rows_affected() == 1),
            Err(error) if is_unique_violation(&error) => Ok(false),
            Err(error) => Err(error.into()),
        }
    }

    #[tracing::instrument(skip_all, name = "db.auth.create_direct_account")]
    async fn create_direct_account(
        &self,
        account: &NewDirectAccount,
    ) -> Result<bool, StorageError> {
        let mut transaction = self.pool.begin().await?;
        let user = if account.replaces_guest {
            sqlx::query(
                "UPDATE users SET kind = 'direct', email = $2, email_verified = TRUE \
                 WHERE id = $1 AND kind = 'anonymous' \
                 AND NOT EXISTS (SELECT 1 FROM users WHERE lower(email) = lower($2) AND email_verified)",
            )
        } else {
            sqlx::query(
                "INSERT INTO users (id, kind, email, email_verified) \
                 SELECT $1, 'direct', $2, TRUE \
                 WHERE NOT EXISTS (SELECT 1 FROM users WHERE lower(email) = lower($2) AND email_verified) \
                 ON CONFLICT DO NOTHING",
            )
        }
        .bind(account.user_id)
        .bind(&account.email)
        .execute(&mut *transaction)
        .await;
        match user {
            Ok(user) if user.rows_affected() == 1 => {}
            Ok(_) => return Ok(false),
            Err(error) if is_unique_violation(&error) => return Ok(false),
            Err(error) => return Err(error.into()),
        }

        if let Some(password_hash) = &account.password_hash {
            sqlx::query(
                "INSERT INTO password_credentials (user_id, password_hash) VALUES ($1, $2)",
            )
            .bind(account.user_id)
            .bind(password_hash)
            .execute(&mut *transaction)
            .await?;
        }
        if let Some(authenticator) = &account.authenticator {
            sqlx::query(
                "INSERT INTO totp_credentials (user_id, secret, last_used_step) \
                 VALUES ($1, $2, $3)",
            )
            .bind(account.user_id)
            .bind(&authenticator.secret)
            .bind(authenticator.step.cast_signed())
            .execute(&mut *transaction)
            .await?;
        }
        if let Some(passkey) = &account.passkey
            && !insert_passkey(&mut *transaction, passkey).await?
        {
            return Ok(false);
        }
        sqlx::query(
            "INSERT INTO recovery_codes (user_id, code_hash) \
             SELECT $1, code_hash FROM UNNEST($2::TEXT[]) AS code_hash",
        )
        .bind(account.user_id)
        .bind(&account.recovery_code_hashes)
        .execute(&mut *transaction)
        .await?;
        sqlx::query("DELETE FROM pending_registrations WHERE id = $1")
            .bind(account.registration_id)
            .execute(&mut *transaction)
            .await?;
        transaction.commit().await?;
        Ok(true)
    }

    #[tracing::instrument(skip_all, name = "db.auth.direct_user_id")]
    async fn direct_user_id(&self, email: &str) -> Result<Option<Uuid>, StorageError> {
        Ok(
            sqlx::query_scalar("SELECT id FROM users WHERE kind = 'direct' AND email = $1")
                .bind(email)
                .fetch_optional(&self.pool)
                .await?,
        )
    }

    #[tracing::instrument(skip_all, name = "db.auth.verified_email_in_use")]
    async fn verified_email_in_use(&self, email: &str) -> Result<bool, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT EXISTS (SELECT 1 FROM users WHERE lower(email) = lower($1) AND email_verified)",
        )
        .bind(email)
        .fetch_one(&self.pool)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.auth.profile")]
    async fn profile(&self, user_id: Uuid) -> Result<Option<UserProfile>, StorageError> {
        let row: Option<(UserKindColumn, Option<String>, bool, bool, Option<String>)> =
            sqlx::query_as(
                "SELECT kind, email, email_verified, is_debug, language FROM users WHERE id = $1",
            )
            .bind(user_id)
            .fetch_optional(&self.pool)
            .await?;
        Ok(row.map(
            |(kind, email, email_verified, is_debug, language)| UserProfile {
                user_id,
                kind: kind.into(),
                email,
                email_verified,
                is_debug,
                language,
            },
        ))
    }

    #[tracing::instrument(skip_all, name = "db.auth.set_language")]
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

    #[tracing::instrument(skip_all, name = "db.auth.set_email")]
    async fn set_email(
        &self,
        user_id: Uuid,
        email: Option<&str>,
        email_verified: bool,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "UPDATE users SET email = $2, email_verified = $3 AND NOT EXISTS ( \
                 SELECT 1 FROM users other \
                 WHERE lower(other.email) = lower($2) AND other.email_verified AND other.id <> $1 \
             ) WHERE id = $1",
        )
        .bind(user_id)
        .bind(email)
        .bind(email_verified)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.change_direct_email")]
    async fn change_direct_email(&self, user_id: Uuid, email: &str) -> Result<bool, StorageError> {
        let result = sqlx::query(
            "UPDATE users SET email = $2, email_verified = TRUE \
             WHERE id = $1 AND kind = 'direct' AND NOT EXISTS ( \
                 SELECT 1 FROM users other \
                 WHERE lower(other.email) = lower($2) AND other.email_verified AND other.id <> $1 \
             )",
        )
        .bind(user_id)
        .bind(email)
        .execute(&self.pool)
        .await;
        match result {
            Ok(updated) => Ok(updated.rows_affected() == 1),
            Err(error) if is_unique_violation(&error) => Ok(false),
            Err(error) => Err(error.into()),
        }
    }

    #[tracing::instrument(skip_all, name = "db.auth.create_guest")]
    async fn create_guest(
        &self,
        user_id: Uuid,
        session_id: Uuid,
        token_hash: &[u8],
        device_name: &str,
    ) -> Result<(), StorageError> {
        let mut transaction = self.pool.begin().await?;
        sqlx::query("INSERT INTO users (id, kind) VALUES ($1, 'anonymous')")
            .bind(user_id)
            .execute(&mut *transaction)
            .await?;
        sqlx::query(
            "INSERT INTO sessions (id, token_hash, user_id, device_name) VALUES ($1, $2, $3, $4)",
        )
        .bind(session_id)
        .bind(token_hash)
        .bind(user_id)
        .bind(device_name)
        .execute(&mut *transaction)
        .await?;
        transaction.commit().await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.abandoned_guests")]
    async fn abandoned_guests(&self) -> Result<Vec<Uuid>, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT u.id FROM users u WHERE u.kind = 'anonymous' \
             AND NOT EXISTS (SELECT 1 FROM sessions s WHERE s.user_id = u.id) \
             AND NOT EXISTS (SELECT 1 FROM pending_registrations r WHERE r.guest_user_id = u.id)",
        )
        .fetch_all(&self.pool)
        .await?)
    }
}
