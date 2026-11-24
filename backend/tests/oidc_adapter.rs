#![allow(clippy::unwrap_used)]

use std::sync::{Arc, Mutex};

use axum::{
    Form, Json, Router,
    extract::State,
    http::StatusCode,
    response::{IntoResponse, Response},
    routing::{get, post},
};
use base64::{Engine, engine::general_purpose::URL_SAFE_NO_PAD};
use ed25519_dalek::SigningKey;
use jsonwebtoken::{Algorithm, EncodingKey, Header, encode};
use seldon::{
    config::OidcProviderConfig,
    domain::auth::{OidcError, OidcProvider},
    infrastructure::oidc::HttpOidcProvider,
};
use serde_json::{Value, json};

const CLIENT_ID: &str = "seldon-test";

struct Key {
    id: String,
    signing: SigningKey,
}

impl Key {
    fn new(id: &str) -> Self {
        Self {
            id: id.to_string(),
            signing: SigningKey::from_bytes(&rand::random::<[u8; 32]>()),
        }
    }

    fn jwk(&self) -> Value {
        json!({
            "kty": "OKP",
            "crv": "Ed25519",
            "alg": "EdDSA",
            "use": "sig",
            "kid": self.id,
            "x": URL_SAFE_NO_PAD.encode(self.signing.verifying_key().to_bytes()),
        })
    }

    fn sign(&self, claims: &Value) -> String {
        let pkcs8_prefix = [
            0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x04, 0x22,
            0x04, 0x20,
        ];
        let der = [&pkcs8_prefix[..], &self.signing.to_bytes()].concat();
        let mut header = Header::new(Algorithm::EdDSA);
        header.kid = Some(self.id.clone());
        encode(&header, claims, &EncodingKey::from_ed_der(&der)).unwrap()
    }
}

struct Issuer {
    url: String,
    published: Mutex<Key>,
    signing: Mutex<Option<Key>>,
    shared_secret: Mutex<Option<Vec<u8>>>,
    audience: Mutex<String>,
    refuse_grants: Mutex<bool>,
    email_verified: Mutex<bool>,
}

impl Issuer {
    fn id_token(&self) -> String {
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_secs();
        let claims = json!({
            "iss": self.url,
            "sub": "user-42",
            "aud": *self.audience.lock().unwrap(),
            "iat": now,
            "exp": now + 300,
            "email": "Alice@Example.test",
            "email_verified": *self.email_verified.lock().unwrap(),
        });
        if let Some(secret) = &*self.shared_secret.lock().unwrap() {
            let mut header = Header::new(Algorithm::HS256);
            header.kid = Some("shared".to_string());
            return encode(&header, &claims, &EncodingKey::from_secret(secret).unwrap()).unwrap();
        }
        match &*self.signing.lock().unwrap() {
            Some(other) => other.sign(&claims),
            None => self.published.lock().unwrap().sign(&claims),
        }
    }
}

async fn discovery(State(issuer): State<Arc<Issuer>>) -> Json<Value> {
    Json(json!({
        "issuer": issuer.url,
        "authorization_endpoint": format!("{}/authorize", issuer.url),
        "token_endpoint": format!("{}/token", issuer.url),
        "jwks_uri": format!("{}/jwks", issuer.url),
    }))
}

async fn jwks(State(issuer): State<Arc<Issuer>>) -> Json<Value> {
    let mut keys = vec![issuer.published.lock().unwrap().jwk()];
    if let Some(secret) = &*issuer.shared_secret.lock().unwrap() {
        keys.push(json!({
            "kty": "oct",
            "alg": "HS256",
            "kid": "shared",
            "k": URL_SAFE_NO_PAD.encode(secret),
        }));
    }
    Json(json!({ "keys": keys }))
}

async fn token(
    State(issuer): State<Arc<Issuer>>,
    Form(form): Form<std::collections::HashMap<String, String>>,
) -> Response {
    if form.get("client_id").map(String::as_str) != Some(CLIENT_ID) {
        return (
            StatusCode::UNAUTHORIZED,
            Json(json!({"error": "invalid_client"})),
        )
            .into_response();
    }
    if *issuer.refuse_grants.lock().unwrap() {
        return (
            StatusCode::BAD_REQUEST,
            Json(json!({"error": "invalid_grant"})),
        )
            .into_response();
    }
    Json(json!({
        "access_token": "access",
        "token_type": "Bearer",
        "id_token": issuer.id_token(),
        "refresh_token": "next-refresh-token",
    }))
    .into_response()
}

async fn start_issuer() -> Arc<Issuer> {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let issuer = Arc::new(Issuer {
        url: format!("http://{}", listener.local_addr().unwrap()),
        published: Mutex::new(Key::new("first")),
        signing: Mutex::new(None),
        shared_secret: Mutex::new(None),
        audience: Mutex::new(CLIENT_ID.to_string()),
        refuse_grants: Mutex::new(false),
        email_verified: Mutex::new(true),
    });
    let router = Router::new()
        .route("/.well-known/openid-configuration", get(discovery))
        .route("/jwks", get(jwks))
        .route("/token", post(token))
        .with_state(issuer.clone());
    tokio::spawn(async move { axum::serve(listener, router).await.unwrap() });
    issuer
}

fn provider_for(issuer_url: &str) -> HttpOidcProvider {
    provider_trusting(issuer_url, false)
}

fn provider_trusting(issuer_url: &str, trust_email: bool) -> HttpOidcProvider {
    provider_with(issuer_url, CLIENT_ID, trust_email)
}

fn provider_with(issuer_url: &str, client_id: &str, trust_email: bool) -> HttpOidcProvider {
    HttpOidcProvider::new(OidcProviderConfig {
        id: "test".to_string(),
        display_name: "Test".to_string(),
        issuer: format!("{issuer_url}/"),
        client_id: client_id.to_string(),
        trust_email,
        listed: true,
    })
}

async fn redeem(
    provider: &HttpOidcProvider,
) -> Result<seldon::entities::auth::OidcTokens, OidcError> {
    provider
        .redeem("code", "verifier", "de.dominikkuenkele.seldon://auth")
        .await
}

#[tokio::test]
async fn a_redeemed_code_yields_the_verified_identity() {
    let issuer = start_issuer().await;
    let provider = provider_for(&issuer.url);

    let tokens = redeem(&provider).await.unwrap();

    assert_eq!(tokens.claims.issuer, issuer.url);
    assert_eq!(tokens.claims.subject, "user-42");
    assert_eq!(tokens.claims.email.as_deref(), Some("alice@example.test"));
    assert!(tokens.claims.email_verified);
    assert_eq!(tokens.refresh_token.as_deref(), Some("next-refresh-token"));
    let info = provider.info().await.unwrap();
    assert_eq!(
        info.authorization_endpoint,
        format!("{}/authorize", issuer.url)
    );
}

#[tokio::test]
async fn an_id_token_not_signed_by_the_issuer_is_rejected() {
    let issuer = start_issuer().await;
    *issuer.signing.lock().unwrap() = Some(Key::new("first"));

    assert!(matches!(
        redeem(&provider_for(&issuer.url)).await,
        Err(OidcError::Rejected)
    ));
}

#[tokio::test]
async fn an_id_token_signed_with_a_published_symmetric_key_is_rejected() {
    let issuer = start_issuer().await;
    *issuer.shared_secret.lock().unwrap() = Some(rand::random::<[u8; 32]>().to_vec());

    assert!(matches!(
        redeem(&provider_for(&issuer.url)).await,
        Err(OidcError::Rejected)
    ));
}

#[tokio::test]
async fn an_id_token_meant_for_another_app_is_rejected() {
    let issuer = start_issuer().await;
    *issuer.audience.lock().unwrap() = "some-other-app".to_string();

    assert!(matches!(
        redeem(&provider_for(&issuer.url)).await,
        Err(OidcError::Rejected)
    ));
}

#[tokio::test]
async fn rotated_signing_keys_are_picked_up() {
    let issuer = start_issuer().await;
    let provider = provider_for(&issuer.url);
    redeem(&provider).await.unwrap();

    *issuer.published.lock().unwrap() = Key::new("second");

    assert!(redeem(&provider).await.is_ok());
}

#[tokio::test]
async fn a_refused_refresh_differs_from_an_unreachable_issuer() {
    let issuer = start_issuer().await;
    let provider = provider_for(&issuer.url);
    assert!(provider.refresh("refresh").await.unwrap().claims.is_some());

    *issuer.refuse_grants.lock().unwrap() = true;
    assert!(matches!(
        provider.refresh("refresh").await,
        Err(OidcError::Rejected)
    ));

    let closed = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let unreachable_url = format!("http://{}", closed.local_addr().unwrap());
    drop(closed);
    assert!(matches!(
        provider_for(&unreachable_url).refresh("refresh").await,
        Err(OidcError::Unavailable)
    ));
}

#[tokio::test]
async fn an_unverified_email_counts_only_for_a_trusted_provider() {
    let issuer = start_issuer().await;
    *issuer.email_verified.lock().unwrap() = false;

    let untrusted = redeem(&provider_for(&issuer.url)).await.unwrap();
    let trusted = redeem(&provider_trusting(&issuer.url, true)).await.unwrap();

    assert!(!untrusted.claims.email_verified);
    assert!(trusted.claims.email_verified);
}

#[tokio::test]
async fn a_misconfigured_client_is_not_mistaken_for_revoked_users() {
    let issuer = start_issuer().await;

    assert!(matches!(
        provider_with(&issuer.url, "renamed-client", false)
            .refresh("refresh")
            .await,
        Err(OidcError::Unavailable)
    ));
}
