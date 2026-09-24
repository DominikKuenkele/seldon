use crate::api::middleware::auth::AuthState;
use crate::domain::auth::{AuthError, Handler};
use crate::entities::user::UserProfile;
use axum::{
    Extension, Json,
    extract::State,
    http::StatusCode,
    response::{IntoResponse, Response},
};
use serde::{Deserialize, Serialize};
use std::sync::Arc;

const MIN_PASSWORD_LENGTH: usize = 6;

#[derive(Debug, Deserialize)]
pub struct RegisterRequest {
    pub email: String,
    pub password: String,
}

#[derive(Debug, Deserialize)]
pub struct LoginRequest {
    pub email: String,
    pub password: String,
}

#[derive(Debug, Deserialize)]
pub struct LogoutRequest {
    pub session_id: String,
}

#[derive(Debug, Deserialize)]
pub struct SetLanguageRequest {
    pub language: Option<String>,
}

#[derive(Debug, Serialize)]
pub struct AuthResponse {
    pub session_id: String,
}

#[derive(Debug, Serialize)]
pub struct ProfileResponse {
    pub user_id: uuid::Uuid,
    pub email: String,
    pub is_debug: bool,
    pub language: Option<String>,
}

impl From<UserProfile> for ProfileResponse {
    fn from(profile: UserProfile) -> Self {
        Self {
            user_id: profile.user_id,
            email: profile.email,
            is_debug: profile.is_debug,
            language: profile.language,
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

pub async fn register(
    State(handler): State<Arc<Handler>>,
    Json(req): Json<RegisterRequest>,
) -> Response {
    if req.email.is_empty() || req.password.is_empty() {
        return error(StatusCode::BAD_REQUEST, "missing_credentials");
    }
    if req.password.len() < MIN_PASSWORD_LENGTH {
        return error(StatusCode::BAD_REQUEST, "password_too_short");
    }

    match handler.register(&req.email, &req.password).await {
        Ok(session_id) => (StatusCode::CREATED, Json(AuthResponse { session_id })).into_response(),
        Err(AuthError::UserAlreadyExists) => {
            tracing::warn!("Registration failed: user already exists");
            error(StatusCode::CONFLICT, "user_already_exists")
        }
        Err(e) => {
            tracing::error!("Registration failed: {}", e);
            error(StatusCode::INTERNAL_SERVER_ERROR, "internal_error")
        }
    }
}

pub async fn login(State(handler): State<Arc<Handler>>, Json(req): Json<LoginRequest>) -> Response {
    if req.email.is_empty() || req.password.is_empty() {
        return error(StatusCode::BAD_REQUEST, "missing_credentials");
    }

    match handler.login(&req.email, &req.password).await {
        Ok(session_id) => (StatusCode::OK, Json(AuthResponse { session_id })).into_response(),
        Err(AuthError::InvalidCredentials) => {
            tracing::warn!("Login failed: invalid credentials");
            error(StatusCode::UNAUTHORIZED, "invalid_credentials")
        }
        Err(e) => {
            tracing::error!("Login failed: {}", e);
            error(StatusCode::INTERNAL_SERVER_ERROR, "internal_error")
        }
    }
}

pub async fn logout(
    State(handler): State<Arc<Handler>>,
    Json(req): Json<LogoutRequest>,
) -> Response {
    if req.session_id.is_empty() {
        return error(StatusCode::BAD_REQUEST, "missing_session_id");
    }

    match handler.logout(&req.session_id).await {
        Ok(true) => StatusCode::NO_CONTENT.into_response(),
        Ok(false) => error(StatusCode::NOT_FOUND, "session_not_found"),
        Err(e) => {
            tracing::error!("Logout failed: {e}");
            error(StatusCode::INTERNAL_SERVER_ERROR, "internal_error")
        }
    }
}

pub async fn me(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> Response {
    match handler.profile(auth.user_id).await {
        Ok(Some(profile)) => Json(ProfileResponse::from(profile)).into_response(),
        Ok(None) => StatusCode::NOT_FOUND.into_response(),
        Err(e) => {
            tracing::error!("Profile lookup failed: {e}");
            error(StatusCode::INTERNAL_SERVER_ERROR, "internal_error")
        }
    }
}

pub async fn set_language(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(req): Json<SetLanguageRequest>,
) -> Response {
    match handler
        .set_language(auth.user_id, req.language.as_deref())
        .await
    {
        Ok(()) => StatusCode::NO_CONTENT.into_response(),
        Err(AuthError::InvalidLanguage) => error(StatusCode::BAD_REQUEST, "invalid_language"),
        Err(e) => {
            tracing::error!("Setting language failed: {e}");
            error(StatusCode::INTERNAL_SERVER_ERROR, "internal_error")
        }
    }
}
