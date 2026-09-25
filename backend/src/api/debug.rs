use std::sync::Arc;

use axum::{
    Extension, Json,
    extract::{Path, State},
    http::StatusCode,
    response::IntoResponse,
};
use serde::Serialize;
use uuid::Uuid;

use crate::{
    api::middleware::auth::AuthState,
    domain::debug::Handler,
    entities::ordering::{Consumption, GraphNode, PrecedenceEdge, ShopGraph},
};

#[derive(Debug, Serialize)]
pub struct ShopGraphResponse {
    pub shop_id: Uuid,
    pub nodes: Vec<GraphNodeResponse>,
    pub edges: Vec<GraphEdgeResponse>,
    pub conflicts: i32,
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
    pub weight: i32,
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
) -> impl IntoResponse {
    match handler.shop_graph(auth.user_id, shop_id).await {
        Ok(Some(graph)) => Json(ShopGraphResponse::from(graph)).into_response(),
        Ok(None) => StatusCode::NOT_FOUND.into_response(),
        Err(error) => {
            tracing::error!("Debug shop graph failed: {error}");
            StatusCode::INTERNAL_SERVER_ERROR.into_response()
        }
    }
}

pub async fn basket_consumptions(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    Path(basket_id): Path<Uuid>,
) -> impl IntoResponse {
    match handler.basket_consumptions(auth.user_id, basket_id).await {
        Ok(Some(consumptions)) => Json(
            consumptions
                .into_iter()
                .map(ConsumptionResponse::from)
                .collect::<Vec<_>>(),
        )
        .into_response(),
        Ok(None) => StatusCode::NOT_FOUND.into_response(),
        Err(error) => {
            tracing::error!("Debug basket consumptions failed: {error}");
            StatusCode::INTERNAL_SERVER_ERROR.into_response()
        }
    }
}
