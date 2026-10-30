use axum::{
    extract::{Request, State},
    http::{HeaderMap, StatusCode, header::AUTHORIZATION},
    middleware::Next,
    response::Response,
};
use std::sync::Arc;
use uuid::Uuid;

use crate::{
    api::{error::ApiError, middleware::client::CLIENT_HEADER},
    domain::auth::Handler,
    entities::{
        client::Client,
        user::{SessionUser, UserKind},
    },
};

#[derive(Clone)]
pub struct AuthState {
    pub user_id: Uuid,
    pub is_debug: bool,
    pub session: SessionUser,
}

pub fn bearer_token(headers: &HeaderMap) -> Option<&str> {
    headers
        .get(AUTHORIZATION)?
        .to_str()
        .ok()?
        .strip_prefix("Bearer ")
        .map(str::trim)
}

/// A guest signing up or logging in keeps their data, so their session comes along.
pub async fn guest_session(auth: &Handler, headers: &HeaderMap) -> Option<SessionUser> {
    let client = headers
        .get(CLIENT_HEADER)
        .and_then(|value| value.to_str().ok()?.parse().ok());
    let session = auth
        .verify_session_from(bearer_token(headers)?, client)
        .await
        .ok()
        .flatten()?;
    (session.kind == UserKind::Anonymous).then_some(session)
}

pub async fn auth_middleware(
    State(auth_handler): State<Arc<Handler>>,
    mut request: Request,
    next: Next,
) -> Result<Response, ApiError> {
    let unauthorized = || ApiError::new(StatusCode::UNAUTHORIZED, "unauthorized");
    let token = bearer_token(request.headers()).ok_or_else(unauthorized)?;
    let client = request.extensions().get::<Client>().copied();
    let session = auth_handler
        .verify_session_from(token, client)
        .await
        .map_err(ApiError::internal)?
        .ok_or_else(unauthorized)?;

    tracing::Span::current().record("enduser.id", tracing::field::display(session.user_id));
    request.extensions_mut().insert(AuthState {
        user_id: session.user_id,
        is_debug: session.is_debug,
        session,
    });

    Ok(next.run(request).await)
}

/// 404 rather than 403, so the endpoints aren't advertised.
pub async fn require_debug(request: Request, next: Next) -> Result<Response, ApiError> {
    let is_debug = request
        .extensions()
        .get::<AuthState>()
        .is_some_and(|auth| auth.is_debug);
    if !is_debug {
        return Err(ApiError::not_found());
    }
    Ok(next.run(request).await)
}
