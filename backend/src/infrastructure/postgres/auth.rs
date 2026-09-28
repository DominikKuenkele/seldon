use std::time::Duration;

use aes_gcm::{
    Aes256Gcm, Key,
    aead::{Aead, Generate, KeyInit, Nonce},
};
use async_trait::async_trait;
use sqlx::PgPool;
use uuid::Uuid;

use crate::{
    domain::{
        auth::{
            ChallengeRepository, CredentialRepository, OidcIdentityRepository, SessionRepository,
            UserRepository,
        },
        error::StorageError,
    },
    entities::user::{
        DeviceSession, LoginChallenge, NewDirectAccount, OidcIdentity, PasswordLogin,
        PasswordReset, PendingRegistration, SessionUser, TotpSecret, UserKind, UserProfile,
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

        sqlx::query("INSERT INTO password_credentials (user_id, password_hash) VALUES ($1, $2)")
            .bind(account.user_id)
            .bind(&account.password_hash)
            .execute(&mut *transaction)
            .await?;
        sqlx::query(
            "INSERT INTO totp_credentials (user_id, secret, last_used_step) VALUES ($1, $2, $3)",
        )
        .bind(account.user_id)
        .bind(&account.totp_secret)
        .bind(account.totp_step as i64)
        .execute(&mut *transaction)
        .await?;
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

    async fn direct_email_taken(&self, email: &str) -> Result<bool, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT EXISTS (SELECT 1 FROM users WHERE kind = 'direct' AND email = $1)",
        )
        .bind(email)
        .fetch_one(&self.pool)
        .await?)
    }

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

    async fn password_hash(&self, user_id: Uuid) -> Result<Option<String>, StorageError> {
        Ok(
            sqlx::query_scalar("SELECT password_hash FROM password_credentials WHERE user_id = $1")
                .bind(user_id)
                .fetch_optional(&self.pool)
                .await?,
        )
    }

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

    async fn totp(&self, user_id: Uuid) -> Result<Option<TotpSecret>, StorageError> {
        let row: Option<(Vec<u8>, Option<Vec<u8>>)> = sqlx::query_as(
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
        .bind(used_step as i64)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    async fn set_pending_totp(&self, user_id: Uuid, secret: &[u8]) -> Result<(), StorageError> {
        sqlx::query("UPDATE totp_credentials SET pending_secret = $2 WHERE user_id = $1")
            .bind(user_id)
            .bind(secret)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    async fn use_totp_step(&self, user_id: Uuid, step: u64) -> Result<bool, StorageError> {
        let updated = sqlx::query(
            "UPDATE totp_credentials SET last_used_step = $2 \
             WHERE user_id = $1 AND (last_used_step IS NULL OR last_used_step < $2)",
        )
        .bind(user_id)
        .bind(step as i64)
        .execute(&self.pool)
        .await?;
        Ok(updated.rows_affected() == 1)
    }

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

    async fn delete_session(&self, user_id: Uuid, session_id: Uuid) -> Result<bool, StorageError> {
        let deleted = sqlx::query("DELETE FROM sessions WHERE id = $1 AND user_id = $2")
            .bind(session_id)
            .bind(user_id)
            .execute(&self.pool)
            .await?;
        Ok(deleted.rows_affected() == 1)
    }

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

    async fn delete_idle_sessions(&self, idle_timeout: Duration) -> Result<(), StorageError> {
        sqlx::query("DELETE FROM sessions WHERE last_used_at <= NOW() - make_interval(secs => $1)")
            .bind(seconds(idle_timeout))
            .execute(&self.pool)
            .await?;
        Ok(())
    }
}

type PendingRegistrationRow = (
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
    async fn create_pending_registration(
        &self,
        registration: &PendingRegistration,
        ttl: Duration,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO pending_registrations \
             (id, email, email_code_hash, guest_user_id, device_name, expires_at) \
             VALUES ($1, $2, $3, $4, $5, NOW() + make_interval(secs => $6))",
        )
        .bind(registration.id)
        .bind(&registration.email)
        .bind(&registration.email_code_hash)
        .bind(registration.guest_user_id)
        .bind(&registration.device_name)
        .bind(seconds(ttl))
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    async fn pending_registration(
        &self,
        id: Uuid,
    ) -> Result<Option<PendingRegistration>, StorageError> {
        let row: Option<PendingRegistrationRow> = sqlx::query_as(
            "SELECT email, email_code_hash, email_confirmed, password_hash, totp_secret, \
             guest_user_id, device_name, attempts \
             FROM pending_registrations WHERE id = $1 AND expires_at > NOW()",
        )
        .bind(id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(row.map(
            |(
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

    async fn confirm_registration_email(
        &self,
        id: Uuid,
        password_hash: &str,
        totp_secret: &[u8],
    ) -> Result<(), StorageError> {
        sqlx::query(
            "UPDATE pending_registrations \
             SET email_confirmed = TRUE, password_hash = $2, totp_secret = $3 WHERE id = $1",
        )
        .bind(id)
        .bind(password_hash)
        .bind(totp_secret)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    async fn count_registration_attempt(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("UPDATE pending_registrations SET attempts = attempts + 1 WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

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

    async fn count_login_attempt(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("UPDATE login_challenges SET attempts = attempts + 1 WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    async fn delete_login_challenge(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("DELETE FROM login_challenges WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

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

    async fn count_password_reset_attempt(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("UPDATE password_resets SET attempts = attempts + 1 WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    async fn delete_password_reset(&self, id: Uuid) -> Result<(), StorageError> {
        sqlx::query("DELETE FROM password_resets WHERE id = $1")
            .bind(id)
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    async fn delete_expired(&self) -> Result<(), StorageError> {
        for table in [
            "pending_registrations",
            "login_challenges",
            "password_resets",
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
