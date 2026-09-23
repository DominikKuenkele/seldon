use crate::api::middleware::auth::AuthState;
use crate::domain::auth::{AuthError, Handler};
use crate::entities::user::UserProfile;
use axum::{Extension, Json, extract::State, http::StatusCode, response::IntoResponse};
use serde::{Deserialize, Serialize};
use std::sync::Arc;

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

#[derive(Debug, Serialize)]
pub struct AuthResponse {
    pub session_id: String,
}

#[derive(Debug, Serialize)]
pub struct ProfileResponse {
    pub user_id: uuid::Uuid,
    pub email: String,
    pub is_debug: bool,
}

impl From<UserProfile> for ProfileResponse {
    fn from(profile: UserProfile) -> Self {
        Self {
            user_id: profile.user_id,
            email: profile.email,
            is_debug: profile.is_debug,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct ErrorResponse {
    pub error: String,
}

pub async fn register(
    State(handler): State<Arc<Handler>>,
    Json(req): Json<RegisterRequest>,
) -> impl IntoResponse {
    if req.email.is_empty() || req.password.is_empty() {
        return (
            StatusCode::BAD_REQUEST,
            Json(ErrorResponse {
                error: "Email and password are required".to_string(),
            }),
        )
            .into_response();
    }

    if req.password.len() < 6 {
        return (
            StatusCode::BAD_REQUEST,
            Json(ErrorResponse {
                error: "Password must be at least 6 characters long".to_string(),
            }),
        )
            .into_response();
    }

    match handler.register(&req.email, &req.password).await {
        Ok(session_id) => (StatusCode::CREATED, Json(AuthResponse { session_id })).into_response(),
        Err(AuthError::UserAlreadyExists) => {
            tracing::warn!("Registration failed: user already exists");
            (
                StatusCode::CONFLICT,
                Json(ErrorResponse {
                    error: "User already exists".to_string(),
                }),
            )
                .into_response()
        }
        Err(e) => {
            tracing::error!("Registration failed: {}", e);
            (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(ErrorResponse {
                    error: e.to_string(),
                }),
            )
                .into_response()
        }
    }
}

pub async fn login(
    State(handler): State<Arc<Handler>>,
    Json(req): Json<LoginRequest>,
) -> impl IntoResponse {
    if req.email.is_empty() || req.password.is_empty() {
        return (
            StatusCode::BAD_REQUEST,
            Json(ErrorResponse {
                error: "Email and password are required".to_string(),
            }),
        )
            .into_response();
    }

    match handler.login(&req.email, &req.password).await {
        Ok(session_id) => (StatusCode::OK, Json(AuthResponse { session_id })).into_response(),
        Err(AuthError::InvalidCredentials) => {
            tracing::warn!("Login failed: invalid credentials");
            (
                StatusCode::UNAUTHORIZED,
                Json(ErrorResponse {
                    error: "Invalid email or password".to_string(),
                }),
            )
                .into_response()
        }
        Err(e) => {
            tracing::error!("Login failed: {}", e);
            (
                StatusCode::INTERNAL_SERVER_ERROR,
                Json(ErrorResponse {
                    error: e.to_string(),
                }),
            )
                .into_response()
        }
    }
}

pub async fn logout(
    State(handler): State<Arc<Handler>>,
    Json(req): Json<LogoutRequest>,
) -> impl IntoResponse {
    if req.session_id.is_empty() {
        return (
            StatusCode::BAD_REQUEST,
            Json(ErrorResponse {
                error: "Session ID is required".to_string(),
            }),
        )
            .into_response();
    }

    let success = match handler.logout(&req.session_id).await {
        Ok(success) => success,
        Err(error) => {
            tracing::error!("Logout failed: {error}");
            return StatusCode::INTERNAL_SERVER_ERROR.into_response();
        }
    };

    if success {
        StatusCode::NO_CONTENT.into_response()
    } else {
        (
            StatusCode::NOT_FOUND,
            Json(ErrorResponse {
                error: "Session not found".to_string(),
            }),
        )
            .into_response()
    }
}

pub async fn me(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> impl IntoResponse {
    match handler.profile(auth.user_id).await {
        Ok(Some(profile)) => Json(ProfileResponse::from(profile)).into_response(),
        Ok(None) => StatusCode::NOT_FOUND.into_response(),
        Err(error) => {
            tracing::error!("Profile lookup failed: {error}");
            StatusCode::INTERNAL_SERVER_ERROR.into_response()
        }
    }
}
