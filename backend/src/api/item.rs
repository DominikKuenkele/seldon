use std::sync::Arc;

use axum::{
    Extension, Json,
    extract::{Path, Query, State},
    http::StatusCode,
    response::IntoResponse,
};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::{
    domain::item::{DeleteOutcome, Handler},
    middleware::auth::AuthState,
};

#[derive(Debug, Deserialize)]
pub struct SearchQuery {
    q: String,
    basket_id: Option<String>,
}

#[derive(Debug, Serialize)]
pub struct ErrorResponse {
    pub error: String,
}

pub async fn search(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Query(params): Query<SearchQuery>,
) -> impl IntoResponse {
    let basket_id = params
        .basket_id
        .as_deref()
        .and_then(|id| Uuid::parse_str(id).ok());

    match handler.search(auth.user_id, &params.q, basket_id).await {
        Ok(suggestions) => Json(suggestions).into_response(),
        Err(error) => {
            tracing::error!("Item search failed: {error}");
            StatusCode::INTERNAL_SERVER_ERROR.into_response()
        }
    }
}

pub async fn delete(
    State(handler): State<Arc<Handler>>,
    Path(item_id): Path<Uuid>,
) -> impl IntoResponse {
    match handler.delete(item_id).await {
        Ok(DeleteOutcome::Deleted) => StatusCode::NO_CONTENT.into_response(),
        Ok(DeleteOutcome::NotFound) => StatusCode::NOT_FOUND.into_response(),
        Ok(DeleteOutcome::InUse) => (
            StatusCode::CONFLICT,
            Json(ErrorResponse {
                error: "Item is still on a list".to_string(),
            }),
        )
            .into_response(),
        Ok(DeleteOutcome::HasHistory) => (
            StatusCode::CONFLICT,
            Json(ErrorResponse {
                error: "Item has consumption history and cannot be deleted".to_string(),
            }),
        )
            .into_response(),
        Err(error) => {
            tracing::error!("Item delete failed: {error}");
            StatusCode::INTERNAL_SERVER_ERROR.into_response()
        }
    }
}
