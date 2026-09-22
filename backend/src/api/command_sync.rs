use std::sync::Arc;

use axum::{
    Extension,
    body::Bytes,
    extract::State,
    http::{StatusCode, header},
    response::IntoResponse,
};
use prost::Message;

use crate::{
    domain::command::Handler,
    entities::protocol::sync::{PullChangesRequest, PushCommandsRequest, PushCommandsResponse},
    middleware::auth::AuthState,
};

pub async fn push(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    body: Bytes,
) -> impl IntoResponse {
    let request = match PushCommandsRequest::decode(body) {
        Ok(request) => request,
        Err(error) => {
            tracing::warn!("Invalid protobuf command request: {error}");
            return StatusCode::BAD_REQUEST.into_response();
        }
    };
    tracing::debug!(?request, "push request");

    let mut results = Vec::with_capacity(request.commands.len());
    for command in request.commands {
        match handler.execute(auth.user_id, &command).await {
            Ok(result) => results.push(result),
            Err(error) => {
                tracing::error!(
                    "Failed to execute command {}: {error:?}",
                    command.command_id
                );
                return StatusCode::INTERNAL_SERVER_ERROR.into_response();
            }
        }
    }

    let response = PushCommandsResponse { results };
    tracing::debug!(?response, "push response");

    let body = response.encode_to_vec();
    ([(header::CONTENT_TYPE, "application/x-protobuf")], body).into_response()
}

pub async fn pull(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    body: Bytes,
) -> impl IntoResponse {
    let request = match PullChangesRequest::decode(body) {
        Ok(request) => request,
        Err(error) => {
            tracing::warn!("Invalid protobuf pull request: {error}");
            return StatusCode::BAD_REQUEST.into_response();
        }
    };
    tracing::debug!(?request, "pull request");

    match handler
        .pull_changes(auth.user_id, request.after_cursor, request.limit)
        .await
    {
        Ok(response) => {
            tracing::debug!(?response, "pull response");
            let body = response.encode_to_vec();
            ([(header::CONTENT_TYPE, "application/x-protobuf")], body).into_response()
        }
        Err(error) => {
            tracing::error!("Failed to pull changes: {error:?}");
            StatusCode::INTERNAL_SERVER_ERROR.into_response()
        }
    }
}
