use std::sync::Arc;

use axum::{
    Extension, Json,
    extract::{Path, State},
    http::{HeaderMap, StatusCode, header::ACCEPT_LANGUAGE},
    response::{IntoResponse, Response},
};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::{
    api::middleware::auth::{AuthState, guest_session},
    domain::auth::{
        AuthError, AuthenticatorSetup, Handler, OidcLogin, PasswordResetCompletion, Session,
    },
    entities::user::{DeviceSession, OidcProviderInfo, UserKind, UserProfile},
};

#[derive(Debug, Deserialize)]
pub struct GuestRequest {
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Deserialize)]
pub struct RegisterRequest {
    pub email: String,
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Deserialize)]
pub struct ConfirmRegistrationEmailRequest {
    pub registration_id: Uuid,
    pub code: String,
    pub password: String,
}

#[derive(Debug, Serialize)]
pub struct RegistrationStartedResponse {
    pub registration_id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct ConfirmRegistrationRequest {
    pub registration_id: Uuid,
    pub code: String,
}

#[derive(Debug, Deserialize)]
pub struct StartPasswordResetRequest {
    pub email: String,
}

#[derive(Debug, Deserialize)]
pub struct CompletePasswordResetRequest {
    pub reset_id: Uuid,
    pub email_code: String,
    pub second_factor: String,
    pub new_password: String,
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Serialize)]
pub struct PasswordResetStartedResponse {
    pub reset_id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct LoginRequest {
    pub email: String,
    pub password: String,
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Deserialize)]
pub struct ConfirmLoginRequest {
    pub challenge_id: Uuid,
    pub code: String,
}

#[derive(Debug, Deserialize)]
pub struct OidcSessionRequest {
    pub provider: String,
    pub code: String,
    pub code_verifier: String,
    pub redirect_uri: String,
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Deserialize)]
pub struct SetLanguageRequest {
    pub language: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct ChangePasswordRequest {
    pub current_password: String,
    pub code: String,
    pub new_password: String,
}

#[derive(Debug, Deserialize)]
pub struct ReauthenticateRequest {
    pub password: String,
    pub code: String,
}

#[derive(Debug, Deserialize)]
pub struct CodeRequest {
    pub code: String,
}

#[derive(Debug, Serialize)]
pub struct SessionResponse {
    pub token: String,
    pub user_id: Uuid,
}

impl From<Session> for SessionResponse {
    fn from(session: Session) -> Self {
        Self {
            token: session.token,
            user_id: session.user_id,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct RegisteredResponse {
    pub token: String,
    pub user_id: Uuid,
    pub recovery_codes: Vec<String>,
}

#[derive(Debug, Serialize)]
pub struct AuthenticatorSetupResponse {
    pub registration_id: Uuid,
    pub secret: String,
    pub otpauth_url: String,
}

impl From<AuthenticatorSetup> for AuthenticatorSetupResponse {
    fn from(setup: AuthenticatorSetup) -> Self {
        Self {
            registration_id: setup.id,
            secret: setup.secret,
            otpauth_url: setup.otpauth_url,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct NewAuthenticatorResponse {
    pub secret: String,
    pub otpauth_url: String,
}

#[derive(Debug, Serialize)]
pub struct LoginChallengeResponse {
    pub challenge_id: Uuid,
}

#[derive(Debug, Serialize)]
pub struct RecoveryCodesResponse {
    pub recovery_codes: Vec<String>,
}

#[derive(Debug, Serialize)]
pub struct OidcProviderResponse {
    pub id: String,
    pub display_name: String,
    pub authorization_endpoint: String,
    pub client_id: String,
    pub scopes: Vec<String>,
}

impl From<OidcProviderInfo> for OidcProviderResponse {
    fn from(info: OidcProviderInfo) -> Self {
        Self {
            id: info.id,
            display_name: info.display_name,
            authorization_endpoint: info.authorization_endpoint,
            client_id: info.client_id,
            scopes: info.scopes,
        }
    }
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum UserKindResponse {
    Guest,
    Direct,
    Oidc,
}

impl From<UserKind> for UserKindResponse {
    fn from(kind: UserKind) -> Self {
        match kind {
            UserKind::Anonymous => Self::Guest,
            UserKind::Direct => Self::Direct,
            UserKind::Oidc => Self::Oidc,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct ProfileResponse {
    pub user_id: Uuid,
    pub kind: UserKindResponse,
    pub email: Option<String>,
    pub email_verified: bool,
    pub is_debug: bool,
    pub language: Option<String>,
}

impl From<UserProfile> for ProfileResponse {
    fn from(profile: UserProfile) -> Self {
        Self {
            user_id: profile.user_id,
            kind: profile.kind.into(),
            email: profile.email,
            email_verified: profile.email_verified,
            is_debug: profile.is_debug,
            language: profile.language,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct DeviceSessionResponse {
    pub id: Uuid,
    pub device_name: String,
    pub created_at_ms: i64,
    pub last_used_at_ms: i64,
    pub current: bool,
}

impl DeviceSessionResponse {
    fn new(session: DeviceSession, current: Uuid) -> Self {
        Self {
            current: session.id == current,
            id: session.id,
            device_name: session.device_name,
            created_at_ms: session.created_at_ms,
            last_used_at_ms: session.last_used_at_ms,
        }
    }
}

/// `error` is a stable code the client translates; the server never builds
/// user-facing text.
#[derive(Debug, Serialize)]
pub struct ErrorResponse {
    pub error: &'static str,
}

fn error(status: StatusCode, code: &'static str) -> Response {
    (status, Json(ErrorResponse { error: code })).into_response()
}

fn error_response(failure: AuthError) -> Response {
    match failure {
        AuthError::InvalidCredentials => error(StatusCode::UNAUTHORIZED, "invalid_credentials"),
        AuthError::InvalidEmail => error(StatusCode::BAD_REQUEST, "invalid_email"),
        AuthError::EmailTaken => error(StatusCode::CONFLICT, "email_taken"),
        AuthError::PasswordTooShort => error(StatusCode::BAD_REQUEST, "password_too_short"),
        AuthError::PasswordTooLong => error(StatusCode::BAD_REQUEST, "password_too_long"),
        AuthError::ExpiredStep => error(StatusCode::GONE, "expired"),
        AuthError::InvalidCode => error(StatusCode::UNAUTHORIZED, "invalid_code"),
        AuthError::NotAllowed => error(StatusCode::FORBIDDEN, "not_allowed"),
        AuthError::UnknownProvider => error(StatusCode::NOT_FOUND, "unknown_provider"),
        AuthError::OidcRejected => error(StatusCode::UNAUTHORIZED, "oidc_rejected"),
        AuthError::OidcUnavailable => error(StatusCode::SERVICE_UNAVAILABLE, "oidc_unavailable"),
        AuthError::InvalidLanguage => error(StatusCode::BAD_REQUEST, "invalid_language"),
        failure @ (AuthError::Storage(_) | AuthError::Hashing(_)) => {
            tracing::error!("Auth request failed: {failure}");
            error(StatusCode::INTERNAL_SERVER_ERROR, "internal_error")
        }
    }
}

fn respond<T: Serialize>(status: StatusCode, result: Result<T, AuthError>) -> Response {
    match result {
        Ok(body) => (status, Json(body)).into_response(),
        Err(failure) => error_response(failure),
    }
}

fn no_content(result: Result<(), AuthError>) -> Response {
    match result {
        Ok(()) => StatusCode::NO_CONTENT.into_response(),
        Err(failure) => error_response(failure),
    }
}

fn device_language(headers: &HeaderMap) -> Option<&str> {
    headers
        .get(ACCEPT_LANGUAGE)?
        .to_str()
        .ok()?
        .split(',')
        .next()
}

pub async fn start_guest(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<GuestRequest>,
) -> Response {
    let session = handler.start_guest(&request.device_name).await;
    respond(StatusCode::CREATED, session.map(SessionResponse::from))
}

pub async fn register(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<RegisterRequest>,
) -> Response {
    let guest = guest_session(&handler, &headers).await;
    let started = handler
        .start_registration(
            &request.email,
            &request.device_name,
            guest,
            device_language(&headers),
        )
        .await
        .map(|registration_id| RegistrationStartedResponse { registration_id });
    respond(StatusCode::ACCEPTED, started)
}

pub async fn confirm_registration_email(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<ConfirmRegistrationEmailRequest>,
) -> Response {
    let setup = handler
        .confirm_registration_email(request.registration_id, &request.code, &request.password)
        .await;
    respond(StatusCode::OK, setup.map(AuthenticatorSetupResponse::from))
}

pub async fn confirm_registration(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<ConfirmRegistrationRequest>,
) -> Response {
    let registered = handler
        .confirm_registration(request.registration_id, &request.code)
        .await
        .map(|registered| RegisteredResponse {
            token: registered.session.token,
            user_id: registered.session.user_id,
            recovery_codes: registered.recovery_codes,
        });
    respond(StatusCode::CREATED, registered)
}

pub async fn login(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<LoginRequest>,
) -> Response {
    let guest = guest_session(&handler, &headers).await;
    let challenge = handler
        .login(
            &request.email,
            &request.password,
            &request.device_name,
            guest,
        )
        .await
        .map(|challenge_id| LoginChallengeResponse { challenge_id });
    respond(StatusCode::OK, challenge)
}

pub async fn confirm_login(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<ConfirmLoginRequest>,
) -> Response {
    let session = handler
        .complete_login(request.challenge_id, &request.code)
        .await;
    respond(StatusCode::OK, session.map(SessionResponse::from))
}

pub async fn start_password_reset(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<StartPasswordResetRequest>,
) -> Response {
    let started = handler
        .start_password_reset(&request.email, device_language(&headers))
        .await
        .map(|reset_id| PasswordResetStartedResponse { reset_id });
    respond(StatusCode::ACCEPTED, started)
}

pub async fn complete_password_reset(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<CompletePasswordResetRequest>,
) -> Response {
    let guest = guest_session(&handler, &headers).await;
    let completion = PasswordResetCompletion {
        reset_id: request.reset_id,
        email_code: &request.email_code,
        second_factor: &request.second_factor,
        new_password: &request.new_password,
        device_name: &request.device_name,
    };
    let session = handler.complete_password_reset(completion, guest).await;
    respond(StatusCode::OK, session.map(SessionResponse::from))
}

pub async fn oidc_providers(State(handler): State<Arc<Handler>>) -> Response {
    let providers: Vec<OidcProviderResponse> = handler
        .oidc_providers()
        .await
        .into_iter()
        .map(OidcProviderResponse::from)
        .collect();
    Json(providers).into_response()
}

pub async fn oidc_session(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<OidcSessionRequest>,
) -> Response {
    let guest = guest_session(&handler, &headers).await;
    let login = OidcLogin {
        provider_id: &request.provider,
        code: &request.code,
        code_verifier: &request.code_verifier,
        redirect_uri: &request.redirect_uri,
        device_name: &request.device_name,
    };
    let session = handler.oidc_login(login, guest).await;
    respond(StatusCode::OK, session.map(SessionResponse::from))
}

pub async fn logout(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> Response {
    no_content(handler.logout(auth.session).await)
}

pub async fn me(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> Response {
    match handler.profile(auth.user_id).await {
        Ok(Some(profile)) => Json(ProfileResponse::from(profile)).into_response(),
        Ok(None) => StatusCode::NOT_FOUND.into_response(),
        Err(failure) => error_response(failure),
    }
}

pub async fn set_language(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<SetLanguageRequest>,
) -> Response {
    no_content(
        handler
            .set_language(auth.user_id, request.language.as_deref())
            .await,
    )
}

pub async fn sessions(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> Response {
    let current = auth.session.session_id;
    let sessions = handler.sessions(auth.user_id).await.map(|sessions| {
        sessions
            .into_iter()
            .map(|session| DeviceSessionResponse::new(session, current))
            .collect::<Vec<_>>()
    });
    respond(StatusCode::OK, sessions)
}

pub async fn revoke_session(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(session_id): Path<Uuid>,
) -> Response {
    match handler.revoke_session(auth.user_id, session_id).await {
        Ok(true) => StatusCode::NO_CONTENT.into_response(),
        Ok(false) => StatusCode::NOT_FOUND.into_response(),
        Err(failure) => error_response(failure),
    }
}

pub async fn change_password(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<ChangePasswordRequest>,
) -> Response {
    no_content(
        handler
            .change_password(
                auth.session,
                &request.current_password,
                &request.code,
                &request.new_password,
            )
            .await,
    )
}

pub async fn start_authenticator_replacement(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<ReauthenticateRequest>,
) -> Response {
    let setup = handler
        .start_authenticator_replacement(auth.session, &request.password, &request.code)
        .await
        .map(|setup| NewAuthenticatorResponse {
            secret: setup.secret,
            otpauth_url: setup.otpauth_url,
        });
    respond(StatusCode::OK, setup)
}

pub async fn confirm_authenticator_replacement(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<CodeRequest>,
) -> Response {
    let codes = handler
        .confirm_authenticator_replacement(auth.session, &request.code)
        .await
        .map(|recovery_codes| RecoveryCodesResponse { recovery_codes });
    respond(StatusCode::OK, codes)
}
