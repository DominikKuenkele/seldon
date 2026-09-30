use std::time::Duration;

use aes_gcm::{
    Aes256Gcm, Key,
    aead::{Aead, Generate, KeyInit, Nonce},
};
use async_trait::async_trait;
use serde::{Deserialize, Serialize};
use sqlx::{PgPool, types::Json};
use uuid::Uuid;
use webauthn_rs::prelude::{
    DiscoverableAuthentication, Passkey, PasskeyAuthentication, PasskeyRegistration,
};

use crate::{
    domain::{
        auth::{
            ChallengeRepository, CredentialRepository, OidcIdentityRepository, PasskeyRepository,
            SessionRepository, UserRepository,
        },
        error::StorageError,
    },
    entities::passkey::{PasskeyCeremony, StoredPasskey},
    entities::user::{
        CredentialRemoval, DeviceSession, EmailChange, LoginChallenge, NewDirectAccount,
        OidcIdentity, PasswordLogin, PasswordReset, PendingRegistration, RemovalOutcome,
        SessionUser, TotpSecret, UserKind, UserProfile, WaysIn,
    },
    infrastructure::postgres::enums::UserKindColumn,
};

const NONCE_LENGTH: usize = 12;

pub struct PgAuthRepository {
    pool: PgPool,
    refresh_token_cipher: Aes256Gcm,
}

#[derive(Debug)]
pub struct InvalidKey;

impl PgAuthRepository {
    pub fn new(pool: PgPool, refresh_token_key: &[u8]) -> Result<Self, InvalidKey> {
        let key = Key::<Aes256Gcm>::try_from(refresh_token_key).map_err(|_| InvalidKey)?;
        Ok(Self {
            pool,
            refresh_token_cipher: Aes256Gcm::new(&key),
        })
    }

    fn encrypt(&self, plaintext: &str) -> Result<Vec<u8>, StorageError> {
        let nonce = Nonce::<Aes256Gcm>::generate();
        let ciphertext = self
            .refresh_token_cipher
            .encrypt(&nonce, plaintext.as_bytes())
            .map_err(|_| StorageError::from(std::io::Error::other("encryption failed")))?;
        Ok([nonce.as_slice(), &ciphertext].concat())
    }

    /// `None` for tokens that no longer decrypt, e.g. after the key was rotated.
    fn decrypt(&self, stored: &[u8]) -> Option<String> {
        let (nonce, ciphertext) = stored.split_at_checked(NONCE_LENGTH)?;
        let nonce = Nonce::<Aes256Gcm>::try_from(nonce).ok()?;
        let plaintext = self.refresh_token_cipher.decrypt(&nonce, ciphertext).ok()?;
        String::from_utf8(plaintext).ok()
    }
}

fn seconds(duration: Duration) -> f64 {
    duration.as_secs_f64()
}

fn is_unique_violation(error: &sqlx::Error) -> bool {
    matches!(error, sqlx::Error::Database(database) if database.is_unique_violation())
}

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
                 WHERE id = $1 AND kind = 'anonymous'",
            )
        } else {
            sqlx::query(
                "INSERT INTO users (id, kind, email, email_verified) \
                 VALUES ($1, 'direct', $2, TRUE) ON CONFLICT DO NOTHING",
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
        sqlx::query("UPDATE users SET email = $2, email_verified = $3 WHERE id = $1")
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
            "UPDATE users SET email = $2, email_verified = TRUE WHERE id = $1 AND kind = 'direct'",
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
    ) -> Result<Option<SessionUser>, StorageError> {
        let row: Option<(Uuid, Uuid, UserKindColumn, bool)> = sqlx::query_as(
            "UPDATE sessions s SET last_used_at = NOW() FROM users u \
             WHERE s.token_hash = $1 AND u.id = s.user_id \
             AND s.last_used_at > NOW() - make_interval(secs => $2) \
             RETURNING s.id, u.id, u.kind, u.is_debug",
        )
        .bind(token_hash)
        .bind(seconds(idle_timeout))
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
    async fn delete_idle_sessions(&self, idle_timeout: Duration) -> Result<(), StorageError> {
        sqlx::query("DELETE FROM sessions WHERE last_used_at <= NOW() - make_interval(secs => $1)")
            .bind(seconds(idle_timeout))
            .execute(&self.pool)
            .await?;
        Ok(())
    }
}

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
    async fn delete_expired(&self) -> Result<(), StorageError> {
        for table in [
            "pending_registrations",
            "login_challenges",
            "password_resets",
            "email_changes",
            "passkey_ceremonies",
        ] {
            sqlx::query(&format!("DELETE FROM {table} WHERE expires_at <= NOW()"))
                .execute(&self.pool)
                .await?;
        }
        Ok(())
    }
}

#[async_trait]
impl OidcIdentityRepository for PgAuthRepository {
    #[tracing::instrument(skip_all, name = "db.auth.identity_user")]
    async fn identity_user(
        &self,
        issuer: &str,
        subject: &str,
    ) -> Result<Option<Uuid>, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT user_id FROM oidc_identities WHERE issuer = $1 AND subject = $2",
        )
        .bind(issuer)
        .bind(subject)
        .fetch_optional(&self.pool)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.auth.save_identity")]
    async fn save_identity(&self, identity: &OidcIdentity) -> Result<(), StorageError> {
        let refresh_token = identity
            .refresh_token
            .as_deref()
            .map(|token| self.encrypt(token))
            .transpose()?;
        sqlx::query(
            "INSERT INTO oidc_identities (issuer, subject, user_id, refresh_token) \
             VALUES ($1, $2, $3, $4) \
             ON CONFLICT (issuer, subject) DO UPDATE SET \
             refresh_token = EXCLUDED.refresh_token, checked_at = NOW()",
        )
        .bind(&identity.issuer)
        .bind(&identity.subject)
        .bind(identity.user_id)
        .bind(refresh_token)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.identities_due_for_check")]
    async fn identities_due_for_check(
        &self,
        checked_before: Duration,
    ) -> Result<Vec<OidcIdentity>, StorageError> {
        let rows: Vec<(String, String, Uuid, Option<Vec<u8>>)> = sqlx::query_as(
            "SELECT issuer, subject, user_id, refresh_token FROM oidc_identities \
             WHERE checked_at <= NOW() - make_interval(secs => $1)",
        )
        .bind(seconds(checked_before))
        .fetch_all(&self.pool)
        .await?;
        Ok(rows
            .into_iter()
            .map(|(issuer, subject, user_id, refresh_token)| OidcIdentity {
                issuer,
                subject,
                user_id,
                refresh_token: refresh_token.and_then(|token| self.decrypt(&token)),
            })
            .collect())
    }
}

#[derive(Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
enum CeremonyJson {
    SignUp {
        registration_id: Uuid,
        state: PasskeyRegistration,
    },
    Reauthentication {
        user_id: Uuid,
        state: PasskeyAuthentication,
    },
    Registration {
        user_id: Uuid,
        name: String,
        state: PasskeyRegistration,
    },
    Login {
        guest_user_id: Option<Uuid>,
        device_name: String,
        state: DiscoverableAuthentication,
    },
    SecondFactor {
        login_challenge_id: Uuid,
        state: PasskeyAuthentication,
    },
}

impl From<&PasskeyCeremony> for CeremonyJson {
    fn from(ceremony: &PasskeyCeremony) -> Self {
        match ceremony {
            PasskeyCeremony::SignUp {
                registration_id,
                state,
            } => Self::SignUp {
                registration_id: *registration_id,
                state: state.clone(),
            },
            PasskeyCeremony::Reauthentication { user_id, state } => Self::Reauthentication {
                user_id: *user_id,
                state: state.clone(),
            },
            PasskeyCeremony::Registration {
                user_id,
                name,
                state,
            } => Self::Registration {
                user_id: *user_id,
                name: name.clone(),
                state: state.clone(),
            },
            PasskeyCeremony::Login {
                guest_user_id,
                device_name,
                state,
            } => Self::Login {
                guest_user_id: *guest_user_id,
                device_name: device_name.clone(),
                state: state.clone(),
            },
            PasskeyCeremony::SecondFactor {
                login_challenge_id,
                state,
            } => Self::SecondFactor {
                login_challenge_id: *login_challenge_id,
                state: state.clone(),
            },
        }
    }
}

impl From<CeremonyJson> for PasskeyCeremony {
    fn from(ceremony: CeremonyJson) -> Self {
        match ceremony {
            CeremonyJson::SignUp {
                registration_id,
                state,
            } => Self::SignUp {
                registration_id,
                state,
            },
            CeremonyJson::Reauthentication { user_id, state } => {
                Self::Reauthentication { user_id, state }
            }
            CeremonyJson::Registration {
                user_id,
                name,
                state,
            } => Self::Registration {
                user_id,
                name,
                state,
            },
            CeremonyJson::Login {
                guest_user_id,
                device_name,
                state,
            } => Self::Login {
                guest_user_id,
                device_name,
                state,
            },
            CeremonyJson::SecondFactor {
                login_challenge_id,
                state,
            } => Self::SecondFactor {
                login_challenge_id,
                state,
            },
        }
    }
}

type PasskeyRow = (Uuid, String, Json<Passkey>, i64, Option<i64>);

#[async_trait]
impl PasskeyRepository for PgAuthRepository {
    #[tracing::instrument(skip_all, name = "db.auth.add_passkey")]
    async fn add_passkey(&self, passkey: &StoredPasskey) -> Result<bool, StorageError> {
        insert_passkey(&self.pool, passkey).await
    }

    #[tracing::instrument(skip_all, name = "db.auth.passkeys")]
    async fn passkeys(&self, user_id: Uuid) -> Result<Vec<StoredPasskey>, StorageError> {
        let rows: Vec<PasskeyRow> = sqlx::query_as(
            "SELECT id, name, credential, \
             (EXTRACT(EPOCH FROM created_at) * 1000)::BIGINT, \
             (EXTRACT(EPOCH FROM last_used_at) * 1000)::BIGINT \
             FROM passkeys WHERE user_id = $1 ORDER BY created_at",
        )
        .bind(user_id)
        .fetch_all(&self.pool)
        .await?;
        Ok(rows
            .into_iter()
            .map(
                |(id, name, Json(key), created_at_ms, last_used_at_ms)| StoredPasskey {
                    id,
                    user_id,
                    name,
                    key,
                    created_at_ms,
                    last_used_at_ms,
                },
            )
            .collect())
    }

    #[tracing::instrument(skip_all, name = "db.auth.save_passkey_use")]
    async fn save_passkey_use(&self, id: Uuid, key: &Passkey) -> Result<(), StorageError> {
        sqlx::query("UPDATE passkeys SET credential = $2, last_used_at = NOW() WHERE id = $1")
            .bind(id)
            .bind(Json(key))
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.create_ceremony")]
    async fn create_ceremony(
        &self,
        id: Uuid,
        ceremony: &PasskeyCeremony,
        ttl: Duration,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO passkey_ceremonies (id, state, expires_at) \
             VALUES ($1, $2, NOW() + make_interval(secs => $3))",
        )
        .bind(id)
        .bind(Json(CeremonyJson::from(ceremony)))
        .bind(seconds(ttl))
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.take_ceremony")]
    async fn take_ceremony(&self, id: Uuid) -> Result<Option<PasskeyCeremony>, StorageError> {
        let state: Option<Json<CeremonyJson>> = sqlx::query_scalar(
            "DELETE FROM passkey_ceremonies WHERE id = $1 AND expires_at > NOW() RETURNING state",
        )
        .bind(id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(state.map(|Json(ceremony)| ceremony.into()))
    }
}

async fn insert_passkey(
    executor: impl sqlx::PgExecutor<'_>,
    passkey: &StoredPasskey,
) -> Result<bool, StorageError> {
    let inserted = sqlx::query(
        "INSERT INTO passkeys (id, user_id, credential_id, name, credential) \
         VALUES ($1, $2, $3, $4, $5) ON CONFLICT DO NOTHING",
    )
    .bind(passkey.id)
    .bind(passkey.user_id)
    .bind(passkey.key.cred_id().as_ref())
    .bind(&passkey.name)
    .bind(Json(&passkey.key))
    .execute(executor)
    .await?;
    Ok(inserted.rows_affected() == 1)
}
