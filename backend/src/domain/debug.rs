use std::{
    collections::{BTreeSet, HashMap},
    sync::Arc,
};

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::{error::StorageError, graph},
    entities::ordering::{Consumption, GraphNode, ShopConsumption, ShopGraph},
};

const CONSUMPTION_LIMIT: i64 = 200;

#[async_trait]
pub trait OrderingInsightsRepository: Send + Sync {
    async fn owns_shop(&self, user_id: Uuid, shop_id: Uuid) -> Result<bool, StorageError>;
    async fn owns_basket(&self, user_id: Uuid, basket_id: Uuid) -> Result<bool, StorageError>;
    async fn current_order(&self, user_id: Uuid, shop_id: Uuid) -> Result<Vec<Uuid>, StorageError>;
    async fn shop_consumptions(
        &self,
        shop_id: Uuid,
        limit: i64,
    ) -> Result<Vec<ShopConsumption>, StorageError>;
    async fn display_names(
        &self,
        user_id: Uuid,
        item_ids: &[Uuid],
    ) -> Result<HashMap<Uuid, String>, StorageError>;
    async fn consumptions(
        &self,
        user_id: Uuid,
        basket_id: Uuid,
        limit: i64,
    ) -> Result<Vec<Consumption>, StorageError>;
}

pub struct Handler {
    repository: Arc<dyn OrderingInsightsRepository>,
    decay_rate: f64,
}

impl Handler {
    pub fn new(repository: Arc<dyn OrderingInsightsRepository>, decay_rate: f64) -> Self {
        Self {
            repository,
            decay_rate,
        }
    }

    #[tracing::instrument(skip_all, fields(%user_id))]
    pub async fn shop_graph(
        &self,
        user_id: Uuid,
        shop_id: Uuid,
    ) -> Result<Option<ShopGraph>, StorageError> {
        if !self.repository.owns_shop(user_id, shop_id).await? {
            return Ok(None);
        }

        let ordered_ids = self.repository.current_order(user_id, shop_id).await?;
        let consumptions = self
            .repository
            .shop_consumptions(shop_id, graph::MAX_CONSUMPTIONS)
            .await?;
        let weights = graph::weights(
            &graph::trips(&graph::considered(&consumptions)),
            self.decay_rate,
        );
        let conflicts = graph::conflicts(&weights, &ordered_ids);

        let mut unordered: BTreeSet<Uuid> = consumptions.iter().map(|c| c.item_id).collect();
        for item_id in &ordered_ids {
            unordered.remove(item_id);
        }

        let all_ids: Vec<Uuid> = ordered_ids.iter().chain(&unordered).copied().collect();
        let names = self.repository.display_names(user_id, &all_ids).await?;

        let nodes = ordered_ids
            .iter()
            .enumerate()
            .map(|(position, item_id)| (*item_id, i32::try_from(position).ok()))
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
            edges: graph::edges(&weights),
            conflicts,
        }))
    }

    #[tracing::instrument(skip_all, fields(%user_id))]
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
