use std::sync::Arc;

use axum::{
    Json,
    extract::{Path, State},
    http::StatusCode,
    response::IntoResponse,
};
use mongodb::bson::oid::ObjectId;

use crate::{
    domain::item::Handler,
    entities::item::{Item, ItemResponse},
};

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
