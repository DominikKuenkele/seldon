use std::{collections::HashMap, sync::Arc};

use axum::{
    Json,
    extract::{Path, State},
    http::StatusCode,
    response::IntoResponse,
};
use mongodb::bson::oid::ObjectId;
use serde::{Deserialize, Serialize};

use crate::{domain::shop::Handler, entities::shop::Shop};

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

pub async fn get_shop(
    State(handler): State<Arc<Handler>>,
    Path(id): Path<ObjectId>,
) -> impl IntoResponse {
    match handler.get_shop(id).await {
        Some(shop) => (StatusCode::OK, Json(ShopResponse::from(shop))).into_response(),
        None => (StatusCode::NOT_FOUND, "Shop not found").into_response(),
    }
}
