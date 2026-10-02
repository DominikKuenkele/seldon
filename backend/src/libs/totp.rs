use totp_rs::{Builder, Totp};

pub fn new_secret() -> Vec<u8> {
    rand::random::<[u8; 20]>().to_vec()
}

pub fn url(secret: &[u8], issuer: &str, account: &str) -> Result<String, String> {
    build(secret, issuer, account)?
        .to_url()
        .map_err(|error| error.to_string())
}

pub fn secret_text(secret: &[u8]) -> String {
    base32::encode(base32::Alphabet::Rfc4648 { padding: false }, secret)
}

/// The matching time step, or `None` if the code is wrong or too old.
pub fn check(secret: &[u8], code: &str, now_secs: u64) -> Option<u64> {
    build(secret, "", "").ok()?.check(code.trim(), now_secs)
}

fn build(secret: &[u8], issuer: &str, account: &str) -> Result<Totp, String> {
    Builder::new()
        .with_secret(secret)
        .with_issuer(Some(issuer.to_owned()).filter(|issuer| !issuer.is_empty()))
        .with_account_name(account)
        .build()
        .map_err(|error| error.to_string())
}

#[cfg(test)]
pub fn generate(secret: &[u8], now_secs: u64) -> String {
    build(secret, "", "")
        .unwrap()
        .generate(now_secs)
        .to_string()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::libs::time::now_secs;

    #[test]
    fn a_code_matches_its_secret_only() {
        let secret = new_secret();
        let code = generate(&secret, now_secs());

        assert!(check(&secret, &code, now_secs()).is_some());
        assert!(check(&new_secret(), &code, now_secs()).is_none());
    }
}
