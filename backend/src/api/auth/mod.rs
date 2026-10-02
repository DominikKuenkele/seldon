use std::sync::Arc;

use axum::{
    Extension, Json,
    extract::{Path, State},
    http::{HeaderMap, StatusCode, header::ACCEPT_LANGUAGE},
    response::{IntoResponse, Response},
};
use uuid::Uuid;

mod dto;

use crate::{
    api::error::{ApiError, ApiResult},
    api::middleware::auth::{AuthState, guest_session},
    config::AndroidApp,
    domain::auth::{AuthError, Handler, OidcLogin, PasswordResetCompletion},
};
use dto::{
    AccountSecurityResponse, AuthenticatorSetupResponse, CodeRequest, CompletePasswordResetRequest,
    ConfirmEmailChangeRequest, ConfirmLoginRequest, ConfirmRegistrationEmailRequest,
    ConfirmRegistrationRequest, DeleteAccountRequest, DeviceSessionResponse,
    EmailChangeStartedResponse, GuestRequest, LoginChallengeResponse, LoginRequest,
    NewAuthenticatorResponse, OidcProviderResponse, OidcSessionRequest, PasskeyFinishRequest,
    PasskeyLoginStartRequest, PasskeyOptionsResponse, PasskeyRegistrationFinishRequest,
    PasskeyRegistrationStartRequest, PasskeyResponse, PasskeySecondFactorStartRequest,
    PasswordResetStartedResponse, ProfileResponse, ProofRequest, ProvenRequest,
    RecoveryCodesResponse, RegisterRequest, RegisteredResponse, RegistrationRequest,
    RegistrationStartedResponse, SessionResponse, SetLanguageRequest, SetPasswordRequest,
    StartEmailChangeRequest, StartPasswordResetRequest,
};

/// `error` is a stable code the client translates; the server never builds
/// user-facing text.
impl From<AuthError> for ApiError {
    fn from(failure: AuthError) -> Self {
        let (status, code) = match failure {
            AuthError::InvalidCredentials => (StatusCode::UNAUTHORIZED, "invalid_credentials"),
            AuthError::InvalidEmail => (StatusCode::BAD_REQUEST, "invalid_email"),
            AuthError::EmailTaken => (StatusCode::CONFLICT, "email_taken"),
            AuthError::PasswordTooShort => (StatusCode::BAD_REQUEST, "password_too_short"),
            AuthError::PasswordTooLong => (StatusCode::BAD_REQUEST, "password_too_long"),
            AuthError::ExpiredStep => (StatusCode::GONE, "expired"),
            AuthError::InvalidCode => (StatusCode::UNAUTHORIZED, "invalid_code"),
            AuthError::NotAllowed => (StatusCode::FORBIDDEN, "not_allowed"),
            AuthError::UnknownProvider => (StatusCode::NOT_FOUND, "unknown_provider"),
            AuthError::OidcRejected => (StatusCode::UNAUTHORIZED, "oidc_rejected"),
            AuthError::OidcUnavailable => (StatusCode::SERVICE_UNAVAILABLE, "oidc_unavailable"),
            AuthError::PasskeyRejected => (StatusCode::UNAUTHORIZED, "passkey_rejected"),
            AuthError::LastWayIn => (StatusCode::CONFLICT, "last_way_in"),
            AuthError::InvalidLanguage => (StatusCode::BAD_REQUEST, "invalid_language"),
            failure @ (AuthError::Storage(_) | AuthError::Hashing(_)) => {
                return ApiError::internal(failure);
            }
        };
        ApiError::new(status, code)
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
) -> ApiResult<impl IntoResponse> {
    let session = handler.start_guest(&request.device_name).await;
    Ok((
        StatusCode::CREATED,
        Json(session.map(SessionResponse::from)?),
    ))
}

pub async fn register(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<RegisterRequest>,
) -> ApiResult<impl IntoResponse> {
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
    Ok((StatusCode::ACCEPTED, Json(started?)))
}

pub async fn confirm_registration_email(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<ConfirmRegistrationEmailRequest>,
) -> ApiResult<impl IntoResponse> {
    handler
        .confirm_registration_email(
            request.registration_id,
            &request.code,
            request.password.as_deref(),
        )
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn start_registration_authenticator(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<RegistrationRequest>,
) -> ApiResult<impl IntoResponse> {
    let setup = handler
        .start_registration_authenticator(request.registration_id)
        .await;
    Ok((
        StatusCode::OK,
        Json(setup.map(AuthenticatorSetupResponse::from)?),
    ))
}

pub async fn start_registration_passkey(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<RegistrationRequest>,
) -> ApiResult<impl IntoResponse> {
    let options = handler
        .start_registration_passkey(request.registration_id)
        .await
        .map(PasskeyOptionsResponse::from);
    Ok((StatusCode::OK, Json(options?)))
}

pub async fn finish_registration_passkey(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<PasskeyRegistrationFinishRequest>,
) -> ApiResult<impl IntoResponse> {
    let registered = handler
        .finish_registration_passkey(request.ceremony_id, &request.credential)
        .await
        .map(RegisteredResponse::from);
    Ok((StatusCode::CREATED, Json(registered?)))
}

pub async fn confirm_registration(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<ConfirmRegistrationRequest>,
) -> ApiResult<impl IntoResponse> {
    let registered = handler
        .confirm_registration(request.registration_id, &request.code)
        .await
        .map(RegisteredResponse::from);
    Ok((StatusCode::CREATED, Json(registered?)))
}

pub async fn login(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<LoginRequest>,
) -> ApiResult<impl IntoResponse> {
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
    Ok((StatusCode::OK, Json(challenge?)))
}

pub async fn confirm_login(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<ConfirmLoginRequest>,
) -> ApiResult<impl IntoResponse> {
    let session = handler
        .complete_login(request.challenge_id, &request.code)
        .await;
    Ok((StatusCode::OK, Json(session.map(SessionResponse::from)?)))
}

pub async fn start_password_reset(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<StartPasswordResetRequest>,
) -> ApiResult<impl IntoResponse> {
    let started = handler
        .start_password_reset(&request.email, device_language(&headers))
        .await
        .map(|reset_id| PasswordResetStartedResponse { reset_id });
    Ok((StatusCode::ACCEPTED, Json(started?)))
}

pub async fn complete_password_reset(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<CompletePasswordResetRequest>,
) -> ApiResult<impl IntoResponse> {
    let guest = guest_session(&handler, &headers).await;
    let completion = PasswordResetCompletion {
        reset_id: request.reset_id,
        email_code: &request.email_code,
        second_factor: &request.second_factor,
        new_password: request.new_password.as_deref(),
        device_name: &request.device_name,
    };
    let session = handler.complete_password_reset(completion, guest).await;
    Ok((StatusCode::OK, Json(session.map(SessionResponse::from)?)))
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
) -> ApiResult<impl IntoResponse> {
    let guest = guest_session(&handler, &headers).await;
    let login = OidcLogin {
        provider_id: &request.provider,
        code: &request.code,
        code_verifier: &request.code_verifier,
        redirect_uri: &request.redirect_uri,
        device_name: &request.device_name,
    };
    let session = handler.oidc_login(login, guest).await;
    Ok((StatusCode::OK, Json(session.map(SessionResponse::from)?)))
}

pub async fn logout(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> ApiResult<impl IntoResponse> {
    handler.logout(auth.session).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn me(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> ApiResult<impl IntoResponse> {
    let profile = handler
        .profile(auth.user_id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    Ok(Json(ProfileResponse::from(profile)))
}

pub async fn set_language(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<SetLanguageRequest>,
) -> ApiResult<impl IntoResponse> {
    handler
        .set_language(auth.user_id, request.language.as_deref())
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn sessions(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> ApiResult<impl IntoResponse> {
    let current = auth.session.session_id;
    let sessions = handler.sessions(auth.user_id).await.map(|sessions| {
        sessions
            .into_iter()
            .map(|session| DeviceSessionResponse::new(session, current))
            .collect::<Vec<_>>()
    });
    Ok((StatusCode::OK, Json(sessions?)))
}

pub async fn revoke_session(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(session_id): Path<Uuid>,
) -> ApiResult<impl IntoResponse> {
    if !handler.revoke_session(auth.user_id, session_id).await? {
        return Err(ApiError::not_found());
    }
    Ok(StatusCode::NO_CONTENT)
}

pub async fn account_security(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> ApiResult<impl IntoResponse> {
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
    Ok((StatusCode::OK, Json(security?)))
}

pub async fn start_reauthentication(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> ApiResult<impl IntoResponse> {
    let options = handler
        .start_reauthentication(auth.session)
        .await
        .map(PasskeyOptionsResponse::from);
    Ok((StatusCode::OK, Json(options?)))
}

pub async fn set_password(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<SetPasswordRequest>,
) -> ApiResult<impl IntoResponse> {
    handler
        .set_password(
            auth.session,
            request.proof.as_proof(),
            &request.new_password,
        )
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn start_email_change(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    headers: HeaderMap,
    Json(request): Json<StartEmailChangeRequest>,
) -> ApiResult<impl IntoResponse> {
    let started = handler
        .start_email_change(
            auth.session,
            request.proof.as_proof(),
            &request.email,
            device_language(&headers),
        )
        .await
        .map(|change_id| EmailChangeStartedResponse { change_id });
    Ok((StatusCode::ACCEPTED, Json(started?)))
}

pub async fn confirm_email_change(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<ConfirmEmailChangeRequest>,
) -> ApiResult<impl IntoResponse> {
    handler
        .confirm_email_change(auth.session, request.change_id, &request.code)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn delete_account(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<DeleteAccountRequest>,
) -> ApiResult<impl IntoResponse> {
    handler
        .delete_account(
            auth.session,
            request.proof.as_ref().map(ProofRequest::as_proof),
        )
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn remove_password(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<ProvenRequest>,
) -> ApiResult<impl IntoResponse> {
    handler
        .remove_password(auth.session, request.proof.as_proof())
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn start_authenticator_setup(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<ProvenRequest>,
) -> ApiResult<impl IntoResponse> {
    let setup = handler
        .start_authenticator_setup(auth.session, request.proof.as_proof())
        .await
        .map(|setup| NewAuthenticatorResponse {
            secret: setup.secret,
            otpauth_url: setup.otpauth_url,
        });
    Ok((StatusCode::OK, Json(setup?)))
}

pub async fn confirm_authenticator_setup(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<CodeRequest>,
) -> ApiResult<impl IntoResponse> {
    let codes = handler
        .confirm_authenticator_setup(auth.session, &request.code)
        .await
        .map(|recovery_codes| RecoveryCodesResponse { recovery_codes });
    Ok((StatusCode::OK, Json(codes?)))
}

pub async fn remove_authenticator(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<ProvenRequest>,
) -> ApiResult<impl IntoResponse> {
    handler
        .remove_authenticator(auth.session, request.proof.as_proof())
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn start_passkey_login(
    State(handler): State<Arc<Handler>>,
    headers: HeaderMap,
    Json(request): Json<PasskeyLoginStartRequest>,
) -> ApiResult<impl IntoResponse> {
    let guest = guest_session(&handler, &headers).await;
    let options = handler
        .start_passkey_login(&request.device_name, guest)
        .await
        .map(PasskeyOptionsResponse::from);
    Ok((StatusCode::OK, Json(options?)))
}

pub async fn finish_passkey_login(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<PasskeyFinishRequest>,
) -> ApiResult<impl IntoResponse> {
    let session = handler
        .finish_passkey_login(request.ceremony_id, &request.credential)
        .await;
    Ok((StatusCode::OK, Json(session.map(SessionResponse::from)?)))
}

pub async fn start_passkey_second_factor(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<PasskeySecondFactorStartRequest>,
) -> ApiResult<impl IntoResponse> {
    let options = handler
        .start_passkey_second_factor(request.challenge_id)
        .await
        .map(PasskeyOptionsResponse::from);
    Ok((StatusCode::OK, Json(options?)))
}

pub async fn finish_passkey_second_factor(
    State(handler): State<Arc<Handler>>,
    Json(request): Json<PasskeyFinishRequest>,
) -> ApiResult<impl IntoResponse> {
    let session = handler
        .finish_passkey_second_factor(request.ceremony_id, &request.credential)
        .await;
    Ok((StatusCode::OK, Json(session.map(SessionResponse::from)?)))
}

pub async fn start_passkey_registration(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<PasskeyRegistrationStartRequest>,
) -> ApiResult<impl IntoResponse> {
    let options = handler
        .start_passkey_registration(auth.session, request.proof.as_proof(), &request.name)
        .await
        .map(PasskeyOptionsResponse::from);
    Ok((StatusCode::OK, Json(options?)))
}

pub async fn finish_passkey_registration(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(request): Json<PasskeyRegistrationFinishRequest>,
) -> ApiResult<impl IntoResponse> {
    handler
        .finish_passkey_registration(auth.session, request.ceremony_id, &request.credential)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn delete_passkey(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(passkey_id): Path<Uuid>,
    Json(request): Json<ProvenRequest>,
) -> ApiResult<impl IntoResponse> {
    if !handler
        .delete_passkey(auth.session, request.proof.as_proof(), passkey_id)
        .await?
    {
        return Err(ApiError::not_found());
    }
    Ok(StatusCode::NO_CONTENT)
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
