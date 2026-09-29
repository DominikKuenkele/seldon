use std::sync::Arc;

use axum::{
    Extension, Json,
    extract::{Path, State},
    http::{HeaderMap, StatusCode, header::ACCEPT_LANGUAGE},
    response::{IntoResponse, Response},
};
use serde::{Deserialize, Serialize};
use uuid::Uuid;
use webauthn_rs::prelude::{PublicKeyCredential, RegisterPublicKeyCredential};

use crate::{
    api::middleware::auth::{AuthState, guest_session},
    config::AndroidApp,
    domain::auth::{
        AuthError, AuthenticatorSetup, Handler, OidcLogin, PasskeyOptions, PasskeySummary,
        PasswordResetCompletion, Proof, Registered, Session,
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
    #[serde(default)]
    pub password: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct RegistrationRequest {
    pub registration_id: Uuid,
}

/// Either the password with a code, or a passkey answering `/auth/me/reauthenticate`.
#[derive(Debug, Deserialize)]
#[serde(untagged)]
pub enum ProofRequest {
    Password {
        password: String,
        code: String,
    },
    Passkey {
        ceremony_id: Uuid,
        credential: Box<PublicKeyCredential>,
    },
}

impl ProofRequest {
    fn as_proof(&self) -> Proof<'_> {
        match self {
            Self::Password { password, code } => Proof::Password { password, code },
            Self::Passkey {
                ceremony_id,
                credential,
            } => Proof::Passkey {
                ceremony_id: *ceremony_id,
                credential,
            },
        }
    }
}

#[derive(Debug, Deserialize)]
pub struct ProvenRequest {
    pub proof: ProofRequest,
}

#[derive(Debug, Deserialize)]
pub struct DeleteAccountRequest {
    pub proof: Option<ProofRequest>,
}

#[derive(Debug, Deserialize)]
pub struct StartEmailChangeRequest {
    pub proof: ProofRequest,
    pub email: String,
}

#[derive(Debug, Serialize)]
pub struct EmailChangeStartedResponse {
    pub change_id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct ConfirmEmailChangeRequest {
    pub change_id: Uuid,
    pub code: String,
}

#[derive(Debug, Deserialize)]
pub struct SetPasswordRequest {
    pub proof: ProofRequest,
    pub new_password: String,
}

#[derive(Debug, Serialize)]
pub struct AccountSecurityResponse {
    pub has_password: bool,
    pub has_authenticator: bool,
    pub passkeys: Vec<PasskeyResponse>,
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
    #[serde(default)]
    pub new_password: Option<String>,
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Serialize)]
pub struct PasswordResetStartedResponse {
    pub reset_id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct PasskeyLoginStartRequest {
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Deserialize)]
pub struct PasskeySecondFactorStartRequest {
    pub challenge_id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct PasskeyFinishRequest {
    pub ceremony_id: Uuid,
    pub credential: PublicKeyCredential,
}

#[derive(Debug, Deserialize)]
pub struct PasskeyRegistrationStartRequest {
    pub proof: ProofRequest,
    #[serde(default)]
    pub name: String,
}

#[derive(Debug, Deserialize)]
pub struct PasskeyRegistrationFinishRequest {
    pub ceremony_id: Uuid,
    pub credential: RegisterPublicKeyCredential,
}

#[derive(Debug, Serialize)]
pub struct PasskeyOptionsResponse<T> {
    pub ceremony_id: Uuid,
    pub options: T,
}

impl<T> From<PasskeyOptions<T>> for PasskeyOptionsResponse<T> {
    fn from(options: PasskeyOptions<T>) -> Self {
        Self {
            ceremony_id: options.ceremony_id,
            options: options.options,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct PasskeyResponse {
    pub id: Uuid,
    pub name: String,
    pub created_at_ms: i64,
    pub last_used_at_ms: Option<i64>,
}

impl From<PasskeySummary> for PasskeyResponse {
    fn from(passkey: PasskeySummary) -> Self {
        Self {
            id: passkey.id,
            name: passkey.name,
            created_at_ms: passkey.created_at_ms,
            last_used_at_ms: passkey.last_used_at_ms,
        }
    }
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
        AuthError::PasskeyRejected => error(StatusCode::UNAUTHORIZED, "passkey_rejected"),
        AuthError::LastWayIn => error(StatusCode::CONFLICT, "last_way_in"),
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
    no_content(
        handler
            .confirm_registration_email(
                request.registration_id,
                &request.code,
                request.password.as_deref(),
            )
            .await,
    )
}

pub async fn start_registration_authenticator(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<RegistrationRequest>,
) -> Response {
    let setup = handler
        .start_registration_authenticator(request.registration_id)
        .await;
    respond(StatusCode::OK, setup.map(AuthenticatorSetupResponse::from))
}

pub async fn start_registration_passkey(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<RegistrationRequest>,
) -> Response {
    let options = handler
        .start_registration_passkey(request.registration_id)
        .await
        .map(PasskeyOptionsResponse::from);
    respond(StatusCode::OK, options)
}

pub async fn finish_registration_passkey(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<PasskeyRegistrationFinishRequest>,
) -> Response {
    let registered = handler
        .finish_registration_passkey(request.ceremony_id, &request.credential)
        .await
        .map(registered_response);
    respond(StatusCode::CREATED, registered)
}

fn registered_response(registered: Registered) -> RegisteredResponse {
    RegisteredResponse {
        token: registered.session.token,
        user_id: registered.session.user_id,
        recovery_codes: registered.recovery_codes,
    }
}

pub async fn confirm_registration(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<ConfirmRegistrationRequest>,
) -> Response {
    let registered = handler
        .confirm_registration(request.registration_id, &request.code)
        .await
        .map(registered_response);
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
        new_password: request.new_password.as_deref(),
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

pub async fn account_security(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> Response {
    let security = handler
        .account_security(auth.user_id)
        .await
        .map(|security| AccountSecurityResponse {
            has_password: security.has_password,
            has_authenticator: security.has_authenticator,
            passkeys: security
                .passkeys
                .into_iter()
                .map(PasskeyResponse::from)
                .collect(),
        });
    respond(StatusCode::OK, security)
}

pub async fn start_reauthentication(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> Response {
    let options = handler
        .start_reauthentication(auth.session)
        .await
        .map(PasskeyOptionsResponse::from);
    respond(StatusCode::OK, options)
}

pub async fn set_password(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<SetPasswordRequest>,
) -> Response {
    no_content(
        handler
            .set_password(
                auth.session,
                request.proof.as_proof(),
                &request.new_password,
            )
            .await,
    )
}

pub async fn start_email_change(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    headers: HeaderMap,
    Json(request): Json<StartEmailChangeRequest>,
) -> Response {
    let started = handler
        .start_email_change(
            auth.session,
            request.proof.as_proof(),
            &request.email,
            device_language(&headers),
        )
        .await
        .map(|change_id| EmailChangeStartedResponse { change_id });
    respond(StatusCode::ACCEPTED, started)
}

pub async fn confirm_email_change(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<ConfirmEmailChangeRequest>,
) -> Response {
    no_content(
        handler
            .confirm_email_change(auth.session, request.change_id, &request.code)
            .await,
    )
}

pub async fn delete_account(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<DeleteAccountRequest>,
) -> Response {
    no_content(
        handler
            .delete_account(
                auth.session,
                request.proof.as_ref().map(ProofRequest::as_proof),
            )
            .await,
    )
}

pub async fn remove_password(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<ProvenRequest>,
) -> Response {
    no_content(
        handler
            .remove_password(auth.session, request.proof.as_proof())
            .await,
    )
}

pub async fn start_authenticator_setup(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<ProvenRequest>,
) -> Response {
    let setup = handler
        .start_authenticator_setup(auth.session, request.proof.as_proof())
        .await
        .map(|setup| NewAuthenticatorResponse {
            secret: setup.secret,
            otpauth_url: setup.otpauth_url,
        });
    respond(StatusCode::OK, setup)
}

pub async fn confirm_authenticator_setup(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<CodeRequest>,
) -> Response {
    let codes = handler
        .confirm_authenticator_setup(auth.session, &request.code)
        .await
        .map(|recovery_codes| RecoveryCodesResponse { recovery_codes });
    respond(StatusCode::OK, codes)
}

pub async fn remove_authenticator(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<ProvenRequest>,
) -> Response {
    no_content(
        handler
            .remove_authenticator(auth.session, request.proof.as_proof())
            .await,
    )
}

pub async fn start_passkey_login(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<PasskeyLoginStartRequest>,
) -> Response {
    let guest = guest_session(&handler, &headers).await;
    let options = handler
        .start_passkey_login(&request.device_name, guest)
        .await
        .map(PasskeyOptionsResponse::from);
    respond(StatusCode::OK, options)
}

pub async fn finish_passkey_login(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<PasskeyFinishRequest>,
) -> Response {
    let session = handler
        .finish_passkey_login(request.ceremony_id, &request.credential)
        .await;
    respond(StatusCode::OK, session.map(SessionResponse::from))
}

pub async fn start_passkey_second_factor(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<PasskeySecondFactorStartRequest>,
) -> Response {
    let options = handler
        .start_passkey_second_factor(request.challenge_id)
        .await
        .map(PasskeyOptionsResponse::from);
    respond(StatusCode::OK, options)
}

pub async fn finish_passkey_second_factor(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<PasskeyFinishRequest>,
) -> Response {
    let session = handler
        .finish_passkey_second_factor(request.ceremony_id, &request.credential)
        .await;
    respond(StatusCode::OK, session.map(SessionResponse::from))
}

pub async fn start_passkey_registration(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<PasskeyRegistrationStartRequest>,
) -> Response {
    let options = handler
        .start_passkey_registration(auth.session, request.proof.as_proof(), &request.name)
        .await
        .map(PasskeyOptionsResponse::from);
    respond(StatusCode::OK, options)
}

pub async fn finish_passkey_registration(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<PasskeyRegistrationFinishRequest>,
) -> Response {
    no_content(
        handler
            .finish_passkey_registration(auth.session, request.ceremony_id, &request.credential)
            .await,
    )
}

pub async fn delete_passkey(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(passkey_id): Path<Uuid>,
    Json(request): Json<ProvenRequest>,
) -> Response {
    match handler
        .delete_passkey(auth.session, request.proof.as_proof(), passkey_id)
        .await
    {
        Ok(true) => StatusCode::NO_CONTENT.into_response(),
        Ok(false) => StatusCode::NOT_FOUND.into_response(),
        Err(failure) => error_response(failure),
    }
}

/// Lets Android use passkeys for `rp_id`; only takes effect if this backend serves
/// that domain's root.
pub async fn assetlinks(State(apps): State<Arc<Vec<AndroidApp>>>) -> Response {
    let statements: Vec<_> = apps
        .iter()
        .map(|app| {
            serde_json::json!({
                "relation": [
                    "delegate_permission/common.handle_all_urls",
                    "delegate_permission/common.get_login_creds"
                ],
                "target": {
                    "namespace": "android_app",
                    "package_name": app.package_name,
                    "sha256_cert_fingerprints": app.sha256_cert_fingerprints,
                },
            })
        })
        .collect();
    Json(statements).into_response()
}
