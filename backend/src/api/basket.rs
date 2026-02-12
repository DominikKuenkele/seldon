use std::sync::Arc;

use axum::{
    Json,
    extract::{Path, State},
    http::StatusCode,
    response::IntoResponse,
};
use mongodb::bson::oid::ObjectId;
use serde::{Deserialize, Serialize};

use crate::{
    domain::basket::Handler,
    entities::basket::{Basket, BasketItem},
};

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct BasketItemResponse {
    pub item_id: String,
    pub name: String,
}

impl From<BasketItem> for BasketItemResponse {
    fn from(basket_item: BasketItem) -> Self {
        Self {
            item_id: basket_item.item_id.to_hex(),
            name: basket_item.name,
        }
    }
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct BasketItemRequest {
    pub name: String,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct ConsumeItemRequest {
    pub shop: ObjectId,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct BasketResponse {
    pub id: String,
    pub name: String,
    pub items: Vec<BasketItemResponse>,
}

impl From<Basket> for BasketResponse {
    fn from(basket: Basket) -> Self {
        Self {
            id: basket
                .id
                .map(|oid| oid.to_hex())
                .unwrap_or_else(|| "unknown".to_string()),
            name: basket.name,
            items: basket.items.into_iter().map(Into::into).collect(),
        }
    }
}

pub async fn get_basket(
    State(handler): State<Arc<Handler>>,
    Path(id): Path<ObjectId>,
) -> impl IntoResponse {
    match handler.get_basket(id).await {
        Some(basket) => (StatusCode::OK, Json(BasketResponse::from(basket))).into_response(),
        None => (StatusCode::NOT_FOUND, "Basket not found").into_response(),
    }
}

pub async fn add_item(
    State(handler): State<Arc<Handler>>,
    Path(id): Path<ObjectId>,
    Json(item): Json<BasketItemRequest>,
) -> impl IntoResponse {
    match handler.add_item(id, &item.name).await {
        Ok(_) => (StatusCode::CREATED).into_response(),
        Err(e) => (StatusCode::INTERNAL_SERVER_ERROR, e).into_response(),
    }
}

pub async fn remove_item(
    State(handler): State<Arc<Handler>>,
    Path((id, item_id)): Path<(ObjectId, ObjectId)>,
) -> impl IntoResponse {
    match handler.remove_item(id, item_id).await {
        Ok(_) => (StatusCode::OK).into_response(),
        Err(e) => (StatusCode::INTERNAL_SERVER_ERROR, e).into_response(),
    }
}

pub async fn consume_item(
    State(handler): State<Arc<Handler>>,
    Path((id, item_id)): Path<(ObjectId, ObjectId)>,
    Json(body): Json<ConsumeItemRequest>,
) -> impl IntoResponse {
    match handler.consume_item(id, item_id, body.shop).await {
        Ok(_) => (StatusCode::OK).into_response(),
        Err(e) => (StatusCode::INTERNAL_SERVER_ERROR, e).into_response(),
    }
}
