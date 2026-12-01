use crate::entities::item::RecommendationSettings;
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
    /// OTLP/HTTP base URL for traces, logs and metrics; unset exports nothing.
    #[serde(default)]
    pub otlp_endpoint: Option<String>,
    #[serde(default)]
    pub environment: Option<String>,
    #[serde(default = "sample_everything")]
    pub trace_sample_ratio: f64,
}

fn sample_everything() -> f64 {
    1.0
}

#[derive(Debug, Clone, Default, Deserialize, Serialize)]
pub struct Clients {
    /// Like `1.2.0+4`; older apps are refused. Unset refuses none.
    #[serde(default)]
    pub min_app_version: Option<String>,
    /// Older apps get a quiet hint; unset means the version this backend was built with.
    #[serde(default)]
    pub recommended_app_version: Option<String>,
    /// Where the update hint leads, `{version}` replaced by the recommended one (`1.2.0`).
    /// Unset means the GitLab release of that version.
    #[serde(default)]
    pub update_url: Option<String>,
}

/// Item recommendations: the aggregation's limits and the thresholds the app decides with.
#[derive(Debug, Clone, Deserialize, Serialize)]
#[serde(default)]
pub struct Recommendations {
    /// Purchase days an item needs before it's ever recommended.
    pub min_purchase_days: usize,
    /// Items per shop of a basket the app gets statistics for.
    pub max_items: usize,
    /// Due once this share of the usual interval has passed.
    pub due_fraction: f64,
    /// No longer recommended after this many intervals: probably not bought any more.
    pub max_overdue_factor: f64,
    /// Never what was bought within these days.
    pub recent_days: u32,
    pub max_shown: u32,
}

impl Default for Recommendations {
    fn default() -> Self {
        Self {
            min_purchase_days: 3,
            max_items: 50,
            due_fraction: 0.9,
            max_overdue_factor: 3.0,
            recent_days: 2,
            max_shown: 5,
        }
    }
}

impl Recommendations {
    /// Inconsistent thresholds would recommend nothing to anyone without a trace.
    pub fn validate(&self) -> Result<(), String> {
        if self.min_purchase_days < 2 {
            return Err("recommendations.min_purchase_days needs two days for an interval".into());
        }
        if !(self.due_fraction > 0.0 && self.due_fraction < self.max_overdue_factor) {
            return Err(
                "recommendations.due_fraction must be above 0 and below max_overdue_factor".into(),
            );
        }
        if self.max_items == 0 || self.max_shown == 0 {
            return Err("recommendations.max_items and max_shown must be above 0".into());
        }
        Ok(())
    }
}

impl From<&Recommendations> for RecommendationSettings {
    fn from(config: &Recommendations) -> Self {
        Self {
            min_purchase_days: config.min_purchase_days,
            max_items: config.max_items,
            due_fraction: config.due_fraction,
            max_overdue_factor: config.max_overdue_factor,
            recent_days: config.recent_days,
            max_shown: config.max_shown,
        }
    }
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Ordering {
    /// After how many newer trips a trip counts half; unset never forgets.
    #[serde(default)]
    pub half_life_trips: Option<NonZeroU32>,
}

/// The operator's facts, from which the backend renders the Impressum, the privacy policy
/// and the Art. 30 record. Without an operator there are no pages; the URL maps override the
/// generated pages for operators with their own.
#[derive(Debug, Clone, Default, Deserialize, Serialize)]
pub struct Legal {
    #[serde(default)]
    pub operator: Option<LegalOperator>,
    #[serde(default)]
    pub imprint_urls: BTreeMap<String, String>,
    #[serde(default)]
    pub privacy_urls: BTreeMap<String, String>,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct LegalOperator {
    pub name: String,
    pub address: Vec<String>,
    pub email: String,
    /// § 5 DDG wants a second quick way to get in touch: a phone number or a contact form.
    #[serde(default)]
    pub phone: Option<String>,
    #[serde(default)]
    pub contact_form: Option<String>,
    /// Processors, e.g. `Hetzner Online GmbH, Gunzenhausen`; unset means self-hosted.
    #[serde(default)]
    pub hosting_provider: Option<String>,
    #[serde(default)]
    pub email_provider: Option<String>,
    #[serde(default)]
    pub observability_provider: Option<String>,
    /// Whether the reverse proxy in front logs IP address, time and requested address.
    #[serde(default)]
    pub reverse_proxy_logs: bool,
    pub log_retention_days: u32,
    pub supervisory_authority: String,
    pub last_updated: String,
    #[serde(default)]
    pub record: LegalRecordDetails,
}

/// Only for the internal Art. 30 record.
#[derive(Debug, Clone, Default, Deserialize, Serialize)]
pub struct LegalRecordDetails {
    #[serde(default)]
    pub transport_encryption: Option<String>,
    #[serde(default)]
    pub network: Option<String>,
    #[serde(default)]
    pub backups: Option<String>,
    #[serde(default)]
    pub server_access: Option<String>,
    #[serde(default)]
    pub grafana_access: Option<String>,
    #[serde(default)]
    pub email_log_retention: Option<String>,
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
    /// `false` keeps the button out of sight, behind "More sign-in options": for a
    /// provider only a few people (e.g. the operator's family) have accounts at.
    #[serde(default = "listed_by_default")]
    pub listed: bool,
}

fn listed_by_default() -> bool {
    true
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
    pub recommendations: Recommendations,
    #[serde(default)]
    pub clients: Clients,
    #[serde(default)]
    pub legal: Legal,
    pub auth: Auth,
    pub smtp: Smtp,
}

impl Config {
    /// `SELDON__SECTION__KEY` overrides a value from the file, so secrets can stay out of it.
    pub fn load(config_file: &str) -> Result<Self, config::ConfigError> {
        Self::load_with_overrides(config_file, None)
    }

    fn load_with_overrides(
        config_file: &str,
        environment: Option<config::Map<String, String>>,
    ) -> Result<Self, config::ConfigError> {
        config::Config::builder()
            .add_source(config::File::with_name(config_file))
            .add_source(
                config::Environment::with_prefix("SELDON")
                    .separator("__")
                    .source(environment),
            )
            .build()?
            .try_deserialize()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn inconsistent_recommendation_thresholds_are_refused() {
        assert!(Recommendations::default().validate().is_ok());
        let overdue_before_due = Recommendations {
            max_overdue_factor: 0.5,
            ..Recommendations::default()
        };
        assert!(overdue_before_due.validate().is_err());
        let nothing_shown = Recommendations {
            max_shown: 0,
            ..Recommendations::default()
        };
        assert!(nothing_shown.validate().is_err());
    }

    #[test]
    fn environment_overrides_the_file() {
        let environment = config::Map::from([
            (
                "SELDON__POSTGRES__DATABASE_URL".to_owned(),
                "postgres://from-env".to_owned(),
            ),
            ("SELDON__SMTP__PORT".to_owned(), "2525".to_owned()),
        ]);

        let config = Config::load_with_overrides(
            concat!(env!("CARGO_MANIFEST_DIR"), "/config/prod.yaml"),
            Some(environment),
        )
        .unwrap();

        assert_eq!(config.postgres.database_url, "postgres://from-env");
        assert_eq!(config.smtp.port, 2525);
        assert_eq!(config.postgres.max_connections, 20);
    }
}
