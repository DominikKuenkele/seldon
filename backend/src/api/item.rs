use std::sync::Arc;

use axum::{
    Extension, Json,
    extract::{Path, Query, State},
    http::StatusCode,
};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::{
    api::{
        error::{ApiError, ApiResult},
        middleware::auth::AuthState,
    },
    domain::item::Handler,
    entities::item::DeleteOutcome,
    entities::item::ItemSuggestion,
};

#[derive(Debug, Deserialize)]
pub struct SearchQuery {
    q: String,
    basket_id: Option<String>,
}

#[derive(Debug, Serialize)]
pub struct ItemSuggestionResponse {
    pub id: Uuid,
    pub name: String,
}

impl From<ItemSuggestion> for ItemSuggestionResponse {
    fn from(suggestion: ItemSuggestion) -> Self {
        Self {
            id: suggestion.id,
            name: suggestion.name,
        }
    }
}

pub async fn search(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Query(params): Query<SearchQuery>,
) -> ApiResult<Json<Vec<ItemSuggestionResponse>>> {
    let basket_id = params
        .basket_id
        .as_deref()
        .and_then(|id| Uuid::parse_str(id).ok());
    let suggestions = handler.search(auth.user_id, &params.q, basket_id).await?;
    Ok(Json(
        suggestions
            .into_iter()
            .map(ItemSuggestionResponse::from)
            .collect(),
    ))
}

pub async fn delete(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(item_id): Path<Uuid>,
) -> ApiResult<StatusCode> {
    match handler.delete(auth.user_id, item_id).await? {
        DeleteOutcome::Deleted => Ok(StatusCode::NO_CONTENT),
        DeleteOutcome::NotFound => Err(ApiError::not_found()),
        DeleteOutcome::InUse => Err(ApiError::new(StatusCode::CONFLICT, "item_in_use")),
    }
}
