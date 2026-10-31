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
    entities::item::{BasketStats, DeleteOutcome, ItemStats, ItemSuggestion},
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

#[derive(Debug, Deserialize)]
pub struct StatsQuery {
    basket_id: Uuid,
}

#[derive(Debug, Serialize)]
pub struct BasketStatsResponse {
    pub config: RecommendationConfigResponse,
    pub items: Vec<ItemStatsResponse>,
}

#[derive(Debug, Serialize)]
pub struct RecommendationConfigResponse {
    pub due_fraction: f64,
    pub max_overdue_factor: f64,
    pub recent_days: u32,
    pub max_shown: u32,
}

#[derive(Debug, Serialize)]
pub struct ItemStatsResponse {
    pub item_id: Uuid,
    pub name: String,
    pub purchase_days: usize,
    pub last_purchase_ms: i64,
    pub interval_days: f64,
    pub shop_ids: Vec<Uuid>,
}

impl From<ItemStats> for ItemStatsResponse {
    fn from(stats: ItemStats) -> Self {
        Self {
            item_id: stats.item_id,
            name: stats.name,
            purchase_days: stats.purchase_days,
            last_purchase_ms: stats.last_purchase_ms,
            interval_days: stats.interval_days,
            shop_ids: stats.shop_ids,
        }
    }
}

impl From<BasketStats> for BasketStatsResponse {
    fn from(stats: BasketStats) -> Self {
        Self {
            config: RecommendationConfigResponse {
                due_fraction: stats.settings.due_fraction,
                max_overdue_factor: stats.settings.max_overdue_factor,
                recent_days: stats.settings.recent_days,
                max_shown: stats.settings.max_shown,
            },
            items: stats
                .items
                .into_iter()
                .map(ItemStatsResponse::from)
                .collect(),
        }
    }
}

pub async fn stats(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Query(params): Query<StatsQuery>,
) -> ApiResult<Json<BasketStatsResponse>> {
    let stats = handler.basket_stats(auth.user_id, params.basket_id).await?;
    Ok(Json(stats.into()))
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
