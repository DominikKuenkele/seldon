use std::{collections::HashMap, sync::Arc};

use axum::{
    Json,
    extract::{Extension, Path, State},
    http::StatusCode,
    response::IntoResponse,
};
use mongodb::bson::oid::ObjectId;
use serde::{Deserialize, Serialize};

use crate::{
    domain::shop::Handler,
    entities::shop::{Shop, ShopMetadata},
    middleware::auth::AuthState,
};

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct ShopResponse {
    pub id: String,
    pub name: String,
    pub layout: HashMap<String, HashMap<String, i32>>,
    pub order: Vec<String>,
}

impl From<Shop> for ShopResponse {
    fn from(shop: Shop) -> Self {
        Self {
            id: shop
                .id
                .map(|oid| oid.to_hex())
                .unwrap_or_else(|| "unknown".to_string()),
            name: shop.name,
            layout: shop
                .layout
                .into_iter()
                .map(|(item, edges)| {
                    let mapped_edges = edges
                        .into_iter()
                        .map(|(leaf, count)| (leaf.to_hex(), count))
                        .collect();
                    (item.to_hex(), mapped_edges)
                })
                .collect(),
            order: shop.order.into_iter().map(|oid| oid.to_hex()).collect(),
        }
    }
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct ShopMetadataResponse {
    pub id: String,
    pub name: String,
}

impl From<ShopMetadata> for ShopMetadataResponse {
    fn from(shop: ShopMetadata) -> Self {
        Self {
            id: shop
                .id
                .map(|oid| oid.to_hex())
                .unwrap_or_else(|| "unknown".to_string()),
            name: shop.name,
        }
    }
}

pub async fn list_shops(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> impl IntoResponse {
    let shops = handler.list_shops(auth.user_id).await;
    Json(
        shops
            .into_iter()
            .map(|basket| ShopMetadataResponse::from(basket))
            .collect::<Vec<_>>(),
    )
}

pub async fn add_shop(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Json(mut shop): Json<Shop>,
) -> impl IntoResponse {
    shop.id = None;
    shop.layout = HashMap::default();
    shop.order = Vec::default();

    match handler.add_shop(shop, auth.user_id).await {
        Ok(id) => (
            StatusCode::CREATED,
            Json(serde_json::json!({ "id": id.to_hex() })),
        )
            .into_response(),
        Err(e) => {
            tracing::error!("Failed to add shop for user {}: {}", auth.user_id, e);
            (StatusCode::BAD_REQUEST, e).into_response()
        }
    }
}

pub async fn delete_shop(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(id): Path<ObjectId>,
) -> impl IntoResponse {
    match handler.delete_shop(id, auth.user_id).await {
        Ok(_) => (StatusCode::OK).into_response(),
        Err(e) => {
            tracing::error!(
                "Failed to delete shop {} for user {}: {}",
                id,
                auth.user_id,
                e
            );
            (StatusCode::NOT_FOUND, "Shop not found").into_response()
        }
    }
}

pub async fn get_shop(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(id): Path<ObjectId>,
) -> impl IntoResponse {
    match handler.get_shop(id, auth.user_id).await {
        Some(shop) => (StatusCode::OK, Json(ShopResponse::from(shop))).into_response(),
        None => (StatusCode::NOT_FOUND, "Shop not found").into_response(),
    }
}
