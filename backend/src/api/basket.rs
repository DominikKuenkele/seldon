use std::sync::Arc;

use axum::{
    Json,
    extract::{Extension, Path, Query, State},
    http::StatusCode,
    response::IntoResponse,
};
use mongodb::bson::oid::ObjectId;
use serde::{Deserialize, Serialize};

use crate::{
    domain::basket::Handler,
    entities::basket::{Basket, BasketItem, BasketMetadata},
    middleware::auth::AuthState,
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

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct BasketMetadataResponse {
    pub id: String,
    pub name: String,
}

impl From<BasketMetadata> for BasketMetadataResponse {
    fn from(basket: BasketMetadata) -> Self {
        Self {
            id: basket
                .id
                .map(|oid| oid.to_hex())
                .unwrap_or_else(|| "unknown".to_string()),
            name: basket.name,
        }
    }
}

pub async fn list_baskets(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> impl IntoResponse {
    let baskets = handler.list_baskets(auth.user_id).await;
    Json(
        baskets
            .into_iter()
            .map(|basket| BasketMetadataResponse::from(basket))
            .collect::<Vec<_>>(),
    )
}

pub async fn add_basket(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(mut basket): Json<Basket>,
) -> impl IntoResponse {
    basket.id = None;
    basket.items = vec![];
    basket.last_consumed_per_user = Default::default();

    match handler.add_basket(basket, auth.user_id).await {
        Ok(id) => (
            StatusCode::CREATED,
            Json(serde_json::json!({ "id": id.to_hex() })),
        )
            .into_response(),
        Err(e) => {
            tracing::error!("Failed to add basket for user {}: {}", auth.user_id, e);
            (StatusCode::INTERNAL_SERVER_ERROR, e).into_response()
        }
    }
}

pub async fn delete_basket(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(id): Path<ObjectId>,
) -> impl IntoResponse {
    match handler.delete_basket(id, auth.user_id).await {
        Ok(_) => (StatusCode::OK).into_response(),
        Err(e) => {
            tracing::error!(
                "Failed to delete basket {} for user {}: {}",
                id,
                auth.user_id,
                e
            );
            (StatusCode::BAD_REQUEST, "Basket not found").into_response()
        }
    }
}

#[derive(Debug, Deserialize)]
pub struct GetBasketQuery {
    pub shop_id: Option<String>,
}

pub async fn get_basket(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(id): Path<ObjectId>,
    Query(params): Query<GetBasketQuery>,
) -> impl IntoResponse {
    let shop_id = params.shop_id.and_then(|id| ObjectId::parse_str(&id).ok());

    match handler.get_basket(id, auth.user_id, shop_id).await {
        Some(basket) => (StatusCode::OK, Json(BasketResponse::from(basket))).into_response(),
        None => (StatusCode::NOT_FOUND, "Basket not found").into_response(),
    }
}

pub async fn add_item(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(id): Path<ObjectId>,
    Json(item): Json<BasketItemRequest>,
) -> impl IntoResponse {
    match handler.add_item(id, &item.name, auth.user_id).await {
        Ok(_) => (StatusCode::CREATED).into_response(),
        Err(e) => {
            tracing::error!(
                "Failed to add item '{}' to basket {} for user {}: {}",
                item.name,
                id,
                auth.user_id,
                e
            );
            (StatusCode::INTERNAL_SERVER_ERROR, e).into_response()
        }
    }
}

pub async fn remove_item(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path((id, item_id)): Path<(ObjectId, ObjectId)>,
) -> impl IntoResponse {
    match handler.remove_item(id, item_id, auth.user_id).await {
        Ok(_) => (StatusCode::OK).into_response(),
        Err(e) => {
            tracing::error!(
                "Failed to remove item {} from basket {} for user {}: {}",
                item_id,
                id,
                auth.user_id,
                e
            );
            (StatusCode::INTERNAL_SERVER_ERROR, e).into_response()
        }
    }
}

pub async fn consume_item(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path((id, item_id)): Path<(ObjectId, ObjectId)>,
    Json(body): Json<ConsumeItemRequest>,
) -> impl IntoResponse {
    match handler
        .consume_item(id, item_id, body.shop, auth.user_id)
        .await
    {
        Ok(_) => (StatusCode::OK).into_response(),
        Err(e) => {
            tracing::error!(
                "Failed to consume item {} from basket {} at shop {} for user {}: {}",
                item_id,
                id,
                body.shop,
                auth.user_id,
                e
            );
            (StatusCode::INTERNAL_SERVER_ERROR, e).into_response()
        }
    }
}
