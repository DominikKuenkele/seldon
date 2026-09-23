use axum::{
    extract::{Request, State},
    http::StatusCode,
    middleware::Next,
    response::Response,
};
use std::sync::Arc;
use uuid::Uuid;

use crate::domain::auth::Handler;

const SESSION_HEADER: &str = "x-session-id";

#[derive(Clone)]
pub struct AuthState {
    pub user_id: Uuid,
    pub is_debug: bool,
}

pub async fn auth_middleware(
    State(auth_handler): State<Arc<Handler>>,
    mut request: Request,
    next: Next,
) -> Result<Response, StatusCode> {
    let session_id = request
        .headers()
        .get(SESSION_HEADER)
        .and_then(|value| value.to_str().ok())
        .ok_or_else(|| {
            tracing::warn!(
                "Authentication failed: missing or invalid {} header",
                SESSION_HEADER
            );
            StatusCode::UNAUTHORIZED
        })?;

    let user = auth_handler
        .verify_session(session_id)
        .await
        .ok()
        .flatten()
        .ok_or_else(|| {
            tracing::warn!("Authentication failed: invalid or expired session");
            StatusCode::UNAUTHORIZED
        })?;

    request.extensions_mut().insert(AuthState {
        user_id: user.user_id,
        is_debug: user.is_debug,
    });

    Ok(next.run(request).await)
}

/// Gates `/debug/*` to users with `users.is_debug`. Must run inside
/// `auth_middleware`. Answers 404 rather than 403 so the endpoints aren't
/// advertised to regular users.
pub async fn require_debug(request: Request, next: Next) -> Result<Response, StatusCode> {
    let is_debug = request
        .extensions()
        .get::<AuthState>()
        .is_some_and(|auth| auth.is_debug);
    if !is_debug {
        return Err(StatusCode::NOT_FOUND);
    }
    Ok(next.run(request).await)
}
