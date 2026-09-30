use std::{sync::LazyLock, time::Instant};

use argon2::{Argon2, PasswordHasher, PasswordVerifier};
use base64::{Engine, engine::general_purpose::URL_SAFE_NO_PAD};
use rand::Rng;
use sha2::{Digest, Sha256};
use totp_rs::{Builder, Totp};

use opentelemetry::KeyValue;

use super::AuthError;
use crate::domain::telemetry::HASH_DURATION;

const TOTP_ISSUER: &str = "Shopping";
const RECOVERY_CODE_COUNT: usize = 10;
const RECOVERY_CODE_ALPHABET: &[u8] = b"abcdefghjkmnpqrstuvwxyz23456789";

pub(super) fn new_token() -> String {
    URL_SAFE_NO_PAD.encode(rand::random::<[u8; 32]>())
}

pub(super) fn hash_token(token: &str) -> Vec<u8> {
    Sha256::digest(token.as_bytes()).to_vec()
}

pub(super) fn hash_code(code: &str) -> String {
    URL_SAFE_NO_PAD.encode(Sha256::digest(code.as_bytes()))
}

pub(super) fn new_numeric_code() -> String {
    format!("{:06}", rand::rng().random_range(0..1_000_000))
}

pub(super) fn new_recovery_codes() -> Vec<String> {
    let mut rng = rand::rng();
    (0..RECOVERY_CODE_COUNT)
        .map(|_| {
            let mut code: String = (0..8)
                .map(|_| {
                    RECOVERY_CODE_ALPHABET[rng.random_range(0..RECOVERY_CODE_ALPHABET.len())]
                        as char
                })
                .collect();
            code.insert(4, '-');
            code
        })
        .collect()
}

pub(super) fn normalize_recovery_code(code: &str) -> String {
    let compact: String = code
        .chars()
        .filter(char::is_ascii_alphanumeric)
        .map(|c| c.to_ascii_lowercase())
        .collect();
    match compact.len() {
        8 => format!("{}-{}", &compact[..4], &compact[4..]),
        _ => compact,
    }
}

pub(super) async fn hash_password(password: &str) -> Result<String, AuthError> {
    let password = password.to_owned();
    run_blocking("hash", move || {
        Argon2::default()
            .hash_password(password.as_bytes())
            .map(|hash| hash.to_string())
            .map_err(|error| AuthError::Hashing(error.to_string()))
    })
    .await
}

/// Without a stored hash, still spends the time of a real check, so response
/// times don't reveal which emails have an account.
pub(super) async fn verify_password(
    password: &str,
    hash: Option<String>,
) -> Result<bool, AuthError> {
    static DECOY_HASH: LazyLock<String> = LazyLock::new(|| {
        Argon2::default()
            .hash_password(b"decoy password")
            .expect("hashing a constant never fails")
            .to_string()
    });
    let password = password.to_owned();
    let matches_real_hash = hash.is_some();
    run_blocking("verify", move || {
        let hash = hash.unwrap_or_else(|| DECOY_HASH.clone());
        let matches = Argon2::default()
            .verify_password(password.as_bytes(), hash.as_str())
            .is_ok();
        Ok(matches && matches_real_hash)
    })
    .await
}

async fn run_blocking<T: Send + 'static>(
    operation: &'static str,
    work: impl FnOnce() -> Result<T, AuthError> + Send + 'static,
) -> Result<T, AuthError> {
    let span = tracing::info_span!("password_hash", operation);
    tokio::task::spawn_blocking(move || {
        let _entered = span.enter();
        let started = Instant::now();
        let result = work();
        HASH_DURATION.record(
            started.elapsed().as_secs_f64(),
            &[KeyValue::new("operation", operation)],
        );
        result
    })
    .await
    .map_err(|error| AuthError::Hashing(error.to_string()))?
}

pub(super) fn new_totp_secret() -> Vec<u8> {
    rand::random::<[u8; 20]>().to_vec()
}

pub(super) fn totp_url(secret: &[u8], account: &str) -> Result<String, AuthError> {
    totp(secret, account)?
        .to_url()
        .map_err(|error| AuthError::Hashing(error.to_string()))
}

pub(super) fn totp_secret_text(secret: &[u8]) -> String {
    base32::encode(base32::Alphabet::Rfc4648 { padding: false }, secret)
}

/// The matching time step, or `None` if the code is wrong or too old.
pub(super) fn check_totp(secret: &[u8], code: &str) -> Option<u64> {
    let time = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .ok()?
        .as_secs();
    totp(secret, "").ok()?.check(code.trim(), time)
}

fn totp(secret: &[u8], account: &str) -> Result<Totp, AuthError> {
    Builder::new()
        .with_secret(secret)
        .with_issuer(Some(TOTP_ISSUER))
        .with_account_name(account)
        .build()
        .map_err(|error| AuthError::Hashing(error.to_string()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn a_password_only_matches_its_own_hash() {
        let hash = hash_password("correct horse").await.unwrap();

        assert!(
            verify_password("correct horse", Some(hash.clone()))
                .await
                .unwrap()
        );
        assert!(!verify_password("wrong horse", Some(hash)).await.unwrap());
        assert!(!verify_password("decoy password", None).await.unwrap());
    }

    #[test]
    fn recovery_codes_are_accepted_however_they_are_typed() {
        let code = new_recovery_codes().remove(0);

        for typed in [code.clone(), code.to_uppercase(), code.replace('-', " ")] {
            assert_eq!(normalize_recovery_code(&typed), code);
        }
    }

    #[test]
    fn a_totp_code_matches_its_secret_only() {
        let secret = new_totp_secret();
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_secs();
        let code = totp(&secret, "").unwrap().generate(now).to_string();

        assert!(check_totp(&secret, &code).is_some());
        assert!(check_totp(&new_totp_secret(), &code).is_none());
    }
}
