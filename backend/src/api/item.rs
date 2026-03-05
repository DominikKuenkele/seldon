use std::sync::Arc;

use axum::{
    Extension, Json,
    extract::{Path, Query, State},
    http::StatusCode,
    response::IntoResponse,
};
use mongodb::bson::oid::ObjectId;
use serde::{Deserialize, Serialize};

use crate::{domain::item::Handler, entities::item::Item, middleware::auth::AuthState};

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct ItemResponse {
    pub id: String,
    pub name: String,
}

impl From<Item> for ItemResponse {
    fn from(item: Item) -> Self {
        Self {
            id: item
                .id
                .map(|oid| oid.to_hex())
                .unwrap_or_else(|| "unknown".to_string()),
            name: item.name,
        }
    }
}

pub async fn get_item(
    State(handler): State<Arc<Handler>>,
    Path(id): Path<ObjectId>,
) -> impl IntoResponse {
    match handler.get_item(id).await {
        Some(item) => (StatusCode::OK, Json(ItemResponse::from(item))).into_response(),
        None => (StatusCode::NOT_FOUND, "Item not found").into_response(),
    }
}

#[derive(Debug, Deserialize)]
pub struct SearchQuery {
    pub q: String,
    pub basket_id: String,
}

pub async fn search_item(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Query(params): Query<SearchQuery>,
) -> impl IntoResponse {
    let basket_id = match ObjectId::parse_str(&params.basket_id) {
        Ok(id) => id,
        Err(_) => return (StatusCode::BAD_REQUEST, "Invalid basket_id").into_response(),
    };

    let items = handler
        .search_items_for_user(auth.user_id, &params.q, basket_id)
        .await;
    Json(
        items
            .into_iter()
            .map(|item| ItemResponse::from(item))
            .collect::<Vec<_>>(),
    )
    .into_response()
}
