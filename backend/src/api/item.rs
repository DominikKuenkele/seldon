use std::sync::Arc;

use axum::{
    Json,
    extract::{Path, Query, State},
    http::StatusCode,
    response::IntoResponse,
};
use mongodb::bson::oid::ObjectId;
use serde::{Deserialize, Serialize};

use crate::{domain::item::Handler, entities::item::Item};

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

pub async fn create_item(
    State(handler): State<Arc<Handler>>,
    Json(mut item): Json<Item>,
) -> impl IntoResponse {
    item.id = None;

    if item.name.is_empty() {
        return (StatusCode::BAD_REQUEST, "Name cannot be empty").into_response();
    }

    match handler.save_item(item).await {
        Ok(id) => (
            StatusCode::CREATED,
            Json(serde_json::json!({ "id": id.to_hex() })),
        )
            .into_response(),
        Err(e) => (StatusCode::INTERNAL_SERVER_ERROR, e).into_response(),
    }
}

#[derive(Debug, Deserialize)]
pub struct SearchQuery {
    pub q: String,
}

pub async fn search_item(
    State(handler): State<Arc<Handler>>,
    Query(params): Query<SearchQuery>,
) -> impl IntoResponse {
    let items = handler.search_item(&params.q).await;
    Json(items).into_response()
}
