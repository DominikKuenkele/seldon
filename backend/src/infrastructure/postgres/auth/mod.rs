use std::time::Duration;

use aes_gcm::{
    Aes256Gcm, Key,
    aead::{Aead, Generate, KeyInit, Nonce},
};
use sqlx::{PgPool, types::Json};

use crate::{domain::error::StorageError, entities::passkey::StoredPasskey};

mod challenges;
mod credentials;
mod oidc_identities;
mod passkeys;
mod sessions;
mod users;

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
