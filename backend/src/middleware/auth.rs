use axum::{
    extract::{Request, State},
    http::StatusCode,
    middleware::Next,
    response::Response,
};
use std::sync::Arc;
use uuid::Uuid;

use crate::domain::postgres_auth::Handler;

const SESSION_HEADER: &str = "x-session-id";

#[derive(Clone)]
pub struct AuthState {
    pub user_id: Uuid,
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

    let user_id = auth_handler
        .verify_session(session_id)
        .await
        .ok()
        .flatten()
        .ok_or_else(|| {
            tracing::warn!("Authentication failed: invalid or expired session");
            StatusCode::UNAUTHORIZED
        })?;

    request.extensions_mut().insert(AuthState { user_id });

    Ok(next.run(request).await)
}
