use std::{sync::LazyLock, time::Instant};

use opentelemetry::KeyValue;

use super::AuthError;
use crate::{
    domain::telemetry::HASH_DURATION,
    libs::{crypto, password, time::now_secs, totp},
};

const TOTP_ISSUER: &str = "Seldon";
const RECOVERY_CODE_COUNT: usize = 10;
const RECOVERY_CODE_ALPHABET: &[u8] = b"abcdefghjkmnpqrstuvwxyz23456789";

pub(super) fn new_token() -> String {
    crypto::random_token()
}

pub(super) fn hash_token(token: &str) -> Vec<u8> {
    crypto::sha256(token)
}

pub(super) fn hash_code(code: &str) -> String {
    crypto::sha256_base64(code)
}

pub(super) fn new_numeric_code() -> String {
    format!("{:06}", crypto::random_below(1_000_000))
}

pub(super) fn new_recovery_codes() -> Vec<String> {
    (0..RECOVERY_CODE_COUNT)
        .map(|_| {
            let mut code = crypto::random_string(RECOVERY_CODE_ALPHABET, 8);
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
        password::hash(&password).map_err(AuthError::Hashing)
    })
    .await
}

/// Without a stored hash, still spends the time of a real check, so response
/// times don't reveal which emails have an account.
pub(super) async fn verify_password(
    password: &str,
    hash: Option<String>,
) -> Result<bool, AuthError> {
    static DECOY_HASH: LazyLock<String> =
        LazyLock::new(|| password::hash("decoy password").expect("hashing a constant never fails"));
    let password = password.to_owned();
    let matches_real_hash = hash.is_some();
    run_blocking("verify", move || {
        let hash = hash.unwrap_or_else(|| DECOY_HASH.clone());
        Ok(password::verify(&password, &hash) && matches_real_hash)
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
    totp::new_secret()
}

pub(super) fn totp_url(secret: &[u8], account: &str) -> Result<String, AuthError> {
    totp::url(secret, TOTP_ISSUER, account).map_err(AuthError::Hashing)
}

pub(super) fn totp_secret_text(secret: &[u8]) -> String {
    totp::secret_text(secret)
}

pub(super) fn check_totp(secret: &[u8], code: &str) -> Option<u64> {
    totp::check(secret, code, now_secs())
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
}
