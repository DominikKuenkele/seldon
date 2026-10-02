use std::sync::Arc;

use axum::{
    Extension, Json,
    extract::{Path, State},
};
use serde::Serialize;
use uuid::Uuid;

use crate::{
    api::{
        error::{ApiError, ApiResult},
        middleware::auth::AuthState,
    },
    domain::debug::Handler,
    entities::ordering::{Consumption, GraphNode, PrecedenceEdge, ShopGraph},
};

#[derive(Debug, Serialize)]
pub struct ShopGraphResponse {
    pub shop_id: Uuid,
    pub nodes: Vec<GraphNodeResponse>,
    pub edges: Vec<GraphEdgeResponse>,
    pub conflicts: f64,
}

#[derive(Debug, Serialize)]
pub struct GraphNodeResponse {
    pub item_id: Uuid,
    pub display_name: Option<String>,
    pub position: Option<i32>,
}

#[derive(Debug, Serialize)]
pub struct GraphEdgeResponse {
    pub before_item_id: Uuid,
    pub after_item_id: Uuid,
    pub weight: f64,
}

#[derive(Debug, Serialize)]
pub struct ConsumptionResponse {
    pub sequence: i64,
    pub basket_item_id: Uuid,
    pub item_id: Uuid,
    pub display_name: String,
    pub shop_id: Uuid,
    pub consumed_at_ms: i64,
}

impl From<ShopGraph> for ShopGraphResponse {
    fn from(graph: ShopGraph) -> Self {
        Self {
            shop_id: graph.shop_id,
            nodes: graph.nodes.into_iter().map(Into::into).collect(),
            edges: graph.edges.into_iter().map(Into::into).collect(),
            conflicts: graph.conflicts,
        }
    }
}

impl From<GraphNode> for GraphNodeResponse {
    fn from(node: GraphNode) -> Self {
        Self {
            item_id: node.item_id,
            display_name: node.display_name,
            position: node.position,
        }
    }
}

impl From<PrecedenceEdge> for GraphEdgeResponse {
    fn from(edge: PrecedenceEdge) -> Self {
        Self {
            before_item_id: edge.before_item_id,
            after_item_id: edge.after_item_id,
            weight: edge.weight,
        }
    }
}

impl From<Consumption> for ConsumptionResponse {
    fn from(consumption: Consumption) -> Self {
        Self {
            sequence: consumption.sequence,
            basket_item_id: consumption.basket_item_id,
            item_id: consumption.item_id,
            display_name: consumption.display_name,
            shop_id: consumption.shop_id,
            consumed_at_ms: consumption.consumed_at_ms,
        }
    }
}

pub async fn shop_graph(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(shop_id): Path<Uuid>,
) -> ApiResult<Json<ShopGraphResponse>> {
    let graph = handler
        .shop_graph(auth.user_id, shop_id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    Ok(Json(graph.into()))
}

pub async fn basket_consumptions(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(basket_id): Path<Uuid>,
) -> ApiResult<Json<Vec<ConsumptionResponse>>> {
    let consumptions = handler
        .basket_consumptions(auth.user_id, basket_id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    Ok(Json(
        consumptions
            .into_iter()
            .map(ConsumptionResponse::from)
            .collect(),
    ))
}
