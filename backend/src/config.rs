use std::{collections::BTreeMap, num::NonZeroU32};

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Postgres {
    pub database_url: String,
    pub max_connections: u32,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Application {
    pub port: u16,
    /// Only browsers need it: the mobile apps don't do CORS.
    #[serde(default)]
    pub web_origins: Vec<String>,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Tracing {
    pub level: String,
    pub format: String,
    pub target: bool,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Ordering {
    /// After how many newer trips a trip counts half; unset never forgets.
    #[serde(default)]
    pub half_life_trips: Option<NonZeroU32>,
}

/// Pages of whoever runs this instance, by language; the app links to them.
#[derive(Debug, Clone, Default, Deserialize, Serialize)]
pub struct Legal {
    #[serde(default)]
    pub imprint_urls: BTreeMap<String, String>,
    #[serde(default)]
    pub privacy_urls: BTreeMap<String, String>,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Auth {
    /// Base64, 32 bytes. Encrypts the OIDC refresh tokens kept for the daily check.
    pub refresh_token_key: String,
    pub requests_per_minute: u32,
    #[serde(default)]
    pub oidc_providers: Vec<OidcProviderConfig>,
    pub passkeys: Passkeys,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Passkeys {
    /// The domain passkeys are bound to; they can't move to another one later.
    pub rp_id: String,
    pub rp_name: String,
    /// Web origins, plus `android:apk-key-hash:<hash>` for each Android app signature.
    pub origins: Vec<String>,
    #[serde(default)]
    pub android_apps: Vec<AndroidApp>,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct AndroidApp {
    pub package_name: String,
    pub sha256_cert_fingerprints: Vec<String>,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct OidcProviderConfig {
    pub id: String,
    pub display_name: String,
    pub issuer: String,
    pub client_id: String,
    /// For a provider you run yourself: Authentik, for one, reports every email
    /// as unverified by default, which would keep its users from being shared with.
    #[serde(default)]
    pub trust_email: bool,
}

#[derive(Debug, Clone, Copy, Deserialize, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum SmtpSecurity {
    None,
    StartTls,
    Tls,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Smtp {
    pub host: String,
    pub port: u16,
    pub security: SmtpSecurity,
    pub username: Option<String>,
    pub password: Option<String>,
    pub from: String,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Config {
    pub application: Application,
    pub postgres: Postgres,
    pub tracing: Tracing,
    pub ordering: Ordering,
    #[serde(default)]
    pub legal: Legal,
    pub auth: Auth,
    pub smtp: Smtp,
}

impl Config {
    pub fn load(config_file: &str) -> Result<Self, config::ConfigError> {
        let config = config::Config::builder()
            .add_source(config::File::with_name(config_file))
            .build()?;

        config.try_deserialize()
    }
}
