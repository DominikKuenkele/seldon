use std::time::Instant;

use async_trait::async_trait;
use jsonwebtoken::{
    Algorithm, DecodingKey, Validation, decode, decode_header,
    jwk::{AlgorithmParameters, JwkSet},
};
use opentelemetry::KeyValue;
use reqwest::StatusCode;
use serde::Deserialize;
use tokio::sync::{OnceCell, RwLock};

use crate::{
    config::OidcProviderConfig,
    domain::auth::{OidcError, OidcProvider},
    domain::telemetry::OIDC_DURATION,
    entities::auth::{OidcTokens, RefreshedTokens},
    entities::user::{OidcClaims, OidcProviderInfo},
};

pub struct HttpOidcProvider {
    config: OidcProviderConfig,
    http: reqwest::Client,
    discovery: OnceCell<Discovery>,
    keys: RwLock<JwkSet>,
}

#[derive(Debug, Clone, Deserialize)]
struct Discovery {
    issuer: String,
    authorization_endpoint: String,
    token_endpoint: String,
    jwks_uri: String,
}

#[derive(Debug, Deserialize)]
struct TokenResponse {
    id_token: Option<String>,
    refresh_token: Option<String>,
}

#[derive(Debug, Deserialize)]
struct TokenErrorResponse {
    error: String,
}

#[derive(Debug, Deserialize)]
struct IdTokenClaims {
    iss: String,
    sub: String,
    email: Option<String>,
    #[serde(default)]
    email_verified: bool,
}

impl HttpOidcProvider {
    async fn measured<T>(
        &self,
        operation: &'static str,
        call: impl Future<Output = Result<T, OidcError>>,
    ) -> Result<T, OidcError> {
        let started = Instant::now();
        let result = call.await;
        let outcome = match &result {
            Ok(_) => "ok",
            Err(OidcError::Rejected) => "rejected",
            Err(OidcError::Unavailable) => "unavailable",
        };
        OIDC_DURATION.record(
            started.elapsed().as_secs_f64(),
            &[
                KeyValue::new("provider", self.config.id.clone()),
                KeyValue::new("operation", operation),
                KeyValue::new("outcome", outcome),
            ],
        );
        result
    }

    pub fn new(config: OidcProviderConfig) -> Self {
        super::tls::install_crypto_provider();
        Self {
            config,
            http: reqwest::Client::new(),
            discovery: OnceCell::new(),
            keys: RwLock::new(JwkSet { keys: Vec::new() }),
        }
    }

    async fn discovery(&self) -> Result<&Discovery, OidcError> {
        self.discovery
            .get_or_try_init(|| async {
                let url = format!(
                    "{}/.well-known/openid-configuration",
                    self.config.issuer.trim_end_matches('/')
                );
                let discovery: Discovery = self.get_json(&url).await?;
                if discovery.issuer.trim_end_matches('/')
                    != self.config.issuer.trim_end_matches('/')
                {
                    tracing::error!(
                        configured = self.config.issuer,
                        announced = discovery.issuer,
                        "OIDC issuer mismatch"
                    );
                    return Err(OidcError::Unavailable);
                }
                Ok(discovery)
            })
            .await
    }

    async fn get_json<T: for<'de> Deserialize<'de>>(&self, url: &str) -> Result<T, OidcError> {
        let response = self.http.get(url).send().await.map_err(unavailable)?;
        if !response.status().is_success() {
            return Err(OidcError::Unavailable);
        }
        response.json().await.map_err(unavailable)
    }

    async fn token_request(&self, form: &[(&str, &str)]) -> Result<TokenResponse, OidcError> {
        let discovery = self.discovery().await?;
        let response = self
            .http
            .post(&discovery.token_endpoint)
            .form(form)
            .send()
            .await
            .map_err(unavailable)?;
        let status = response.status();
        if status.is_success() {
            return response.json().await.map_err(unavailable);
        }
        let error = response
            .json::<TokenErrorResponse>()
            .await
            .map(|body| body.error)
            .unwrap_or_default();
        tracing::warn!(provider = self.config.id, %status, error, "OIDC token request refused");
        // Anything else, like `invalid_client`, is our misconfiguration: signing
        // everyone out over it would be wrong.
        if status == StatusCode::BAD_REQUEST && error == "invalid_grant" {
            Err(OidcError::Rejected)
        } else {
            Err(OidcError::Unavailable)
        }
    }

    async fn verify_id_token(&self, id_token: &str) -> Result<OidcClaims, OidcError> {
        let header = decode_header(id_token).map_err(rejected)?;
        let kid = header.kid.clone().unwrap_or_default();
        let (key, key_algorithm) = match self.key(&kid).await {
            Some(key) => key,
            None => {
                self.refresh_keys().await?;
                self.key(&kid).await.ok_or(OidcError::Rejected)?
            }
        };
        let discovery = self.discovery().await?;
        let mut validation = Validation::new(key_algorithm.unwrap_or(header.alg));
        validation.set_issuer(&[&discovery.issuer]);
        validation.set_audience(&[&self.config.client_id]);
        let claims = decode::<IdTokenClaims>(id_token, &key, &validation)
            .map_err(rejected)?
            .claims;
        Ok(OidcClaims {
            issuer: claims.iss,
            subject: claims.sub,
            email_verified: claims.email.is_some()
                && (claims.email_verified || self.config.trust_email),
            email: claims.email.map(|email| email.trim().to_lowercase()),
        })
    }

    async fn key(&self, kid: &str) -> Option<(DecodingKey, Option<Algorithm>)> {
        let keys = self.keys.read().await;
        let jwk = if kid.is_empty() {
            keys.keys.first()
        } else {
            keys.find(kid)
        }?;
        // A symmetric key in a public JWKS would let anyone sign ID tokens.
        if matches!(jwk.algorithm, AlgorithmParameters::OctetKey(_)) {
            return None;
        }
        let algorithm = jwk
            .common
            .key_algorithm
            .map(Algorithm::try_from)
            .transpose()
            .ok()?;
        Some((DecodingKey::from_jwk(jwk).ok()?, algorithm))
    }

    async fn refresh_keys(&self) -> Result<(), OidcError> {
        let jwks_uri = self.discovery().await?.jwks_uri.clone();
        let keys: JwkSet = self.get_json(&jwks_uri).await?;
        *self.keys.write().await = keys;
        Ok(())
    }
}

fn unavailable(error: reqwest::Error) -> OidcError {
    tracing::warn!("OIDC provider unreachable: {error}");
    OidcError::Unavailable
}

fn rejected(error: jsonwebtoken::errors::Error) -> OidcError {
    tracing::warn!("OIDC ID token rejected: {error}");
    OidcError::Rejected
}

#[async_trait]
impl OidcProvider for HttpOidcProvider {
    fn id(&self) -> &str {
        &self.config.id
    }

    fn issuer(&self) -> &str {
        &self.config.issuer
    }

    #[tracing::instrument(skip_all, fields(provider = %self.config.id))]
    async fn info(&self) -> Result<OidcProviderInfo, OidcError> {
        self.measured("info", async {
            let discovery = self.discovery().await?;
            Ok(OidcProviderInfo {
                id: self.config.id.clone(),
                display_name: self.config.display_name.clone(),
                authorization_endpoint: discovery.authorization_endpoint.clone(),
                client_id: self.config.client_id.clone(),
                listed: self.config.listed,
                scopes: vec![
                    "openid".into(),
                    "email".into(),
                    "profile".into(),
                    "offline_access".into(),
                ],
            })
        })
        .await
    }

    #[tracing::instrument(skip_all, fields(provider = %self.config.id))]
    async fn redeem(
        &self,
        code: &str,
        code_verifier: &str,
        redirect_uri: &str,
    ) -> Result<OidcTokens, OidcError> {
        self.measured("redeem", async {
            let response = self
                .token_request(&[
                    ("grant_type", "authorization_code"),
                    ("code", code),
                    ("code_verifier", code_verifier),
                    ("redirect_uri", redirect_uri),
                    ("client_id", &self.config.client_id),
                ])
                .await?;
            let id_token = response.id_token.ok_or(OidcError::Rejected)?;
            Ok(OidcTokens {
                claims: self.verify_id_token(&id_token).await?,
                refresh_token: response.refresh_token,
            })
        })
        .await
    }

    #[tracing::instrument(skip_all, fields(provider = %self.config.id))]
    async fn refresh(&self, refresh_token: &str) -> Result<RefreshedTokens, OidcError> {
        self.measured("refresh", async {
            let response = self
                .token_request(&[
                    ("grant_type", "refresh_token"),
                    ("refresh_token", refresh_token),
                    ("client_id", &self.config.client_id),
                ])
                .await?;
            let claims = match response.id_token {
                Some(id_token) => Some(self.verify_id_token(&id_token).await?),
                None => None,
            };
            Ok(RefreshedTokens {
                claims,
                refresh_token: response.refresh_token,
            })
        })
        .await
    }
}
