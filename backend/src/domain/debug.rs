use std::{
    collections::{BTreeSet, HashMap},
    sync::Arc,
};

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::{error::StorageError, graph},
    entities::ordering::{Consumption, GraphNode, ShopGraph, TransitionEdge},
};

const CONSUMPTION_LIMIT: i64 = 200;

/// Read-only access to the ordering feature's persisted state.
#[async_trait]
pub trait OrderingInsightsRepository: Send + Sync {
    async fn owns_shop(&self, user_id: Uuid, shop_id: Uuid) -> Result<bool, StorageError>;
    async fn owns_basket(&self, user_id: Uuid, basket_id: Uuid) -> Result<bool, StorageError>;
    /// The order clients currently have: the one in the shop's latest
    /// snapshot. Empty if it was never solved.
    async fn current_order(&self, user_id: Uuid, shop_id: Uuid) -> Result<Vec<Uuid>, StorageError>;
    /// Heaviest first.
    async fn transitions(&self, shop_id: Uuid) -> Result<Vec<TransitionEdge>, StorageError>;
    /// Names from `basket_items` rows in baskets the user is a member of
    /// (most recent wins), never the global catalog's. Graph nodes that only
    /// come from other people's baskets get no name.
    async fn display_names(
        &self,
        user_id: Uuid,
        item_ids: &[Uuid],
    ) -> Result<HashMap<Uuid, String>, StorageError>;
    /// All members' consumptions in the basket, newest first.
    async fn consumptions(
        &self,
        user_id: Uuid,
        basket_id: Uuid,
        limit: i64,
    ) -> Result<Vec<Consumption>, StorageError>;
}

/// Views of the ordering feature's internals, for users with
/// `users.is_debug`. Everything is still scoped to shops/baskets the
/// requesting user is a member of.
pub struct Handler {
    repository: Arc<dyn OrderingInsightsRepository>,
}

impl Handler {
    pub fn new(repository: Arc<dyn OrderingInsightsRepository>) -> Self {
        Self { repository }
    }

    /// `None` if the shop doesn't exist or isn't owned by `user_id`.
    pub async fn shop_graph(
        &self,
        user_id: Uuid,
        shop_id: Uuid,
    ) -> Result<Option<ShopGraph>, StorageError> {
        if !self.repository.owns_shop(user_id, shop_id).await? {
            return Ok(None);
        }

        let ordered_ids = self.repository.current_order(user_id, shop_id).await?;
        let edges = self.repository.transitions(shop_id).await?;

        let score = graph::total_score(&graph::adjacency(&edges), &ordered_ids);

        // Items with edges but no stored position (shouldn't normally
        // happen, since every consumption re-solves the order).
        let mut unordered: BTreeSet<Uuid> = edges
            .iter()
            .flat_map(|edge| [edge.from_item_id, edge.to_item_id])
            .collect();
        for item_id in &ordered_ids {
            unordered.remove(item_id);
        }

        let all_ids: Vec<Uuid> = ordered_ids.iter().chain(&unordered).copied().collect();
        let names = self.repository.display_names(user_id, &all_ids).await?;

        let nodes = ordered_ids
            .iter()
            .enumerate()
            .map(|(position, item_id)| (*item_id, Some(position as i32)))
            .chain(unordered.into_iter().map(|item_id| (item_id, None)))
            .map(|(item_id, position)| GraphNode {
                item_id,
                display_name: names.get(&item_id).cloned(),
                position,
            })
            .collect();

        Ok(Some(ShopGraph {
            shop_id,
            nodes,
            edges,
            score,
        }))
    }

    /// Most recent consumptions in a basket, newest first. `None` if the
    /// basket doesn't exist or isn't owned by `user_id`.
    pub async fn basket_consumptions(
        &self,
        user_id: Uuid,
        basket_id: Uuid,
    ) -> Result<Option<Vec<Consumption>>, StorageError> {
        if !self.repository.owns_basket(user_id, basket_id).await? {
            return Ok(None);
        }
        self.repository
            .consumptions(user_id, basket_id, CONSUMPTION_LIMIT)
            .await
            .map(Some)
    }
}
