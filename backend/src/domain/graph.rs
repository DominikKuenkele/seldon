use std::collections::HashMap;

use mongodb::bson::oid::ObjectId;
use rand::seq::SliceRandom;
use rand::{SeedableRng, rngs::SmallRng};

use crate::config::config::Graph;

pub struct Service {
    random_starts: u64,
}

impl Service {
    pub fn new(config: &Graph) -> Self {
        return Self {
            random_starts: config.random_starts,
        };
    }

    pub fn solve_graph(&self, graph: &HashMap<ObjectId, HashMap<ObjectId, i32>>) -> Vec<ObjectId> {
        if graph.is_empty() {
            return vec![];
        }

        let all_nodes: Vec<ObjectId> = graph.keys().cloned().collect();

        let mut best_order = all_nodes.clone();
        let mut best_score = i32::MIN;
        let mut working_order = all_nodes.clone();

        for seed in 0..self.random_starts {
            let mut rng = SmallRng::seed_from_u64(seed);
            working_order.clone_from(&all_nodes);
            working_order.shuffle(&mut rng);

            loop {
                let mut swapped = false;

                for i in 0..working_order.len().saturating_sub(3) {
                    let cost_current = self.calculate_window_cost(graph, &working_order, i);

                    working_order.swap(i + 1, i + 2);

                    let cost_swapped = self.calculate_window_cost(graph, &working_order, i);

                    if cost_swapped > cost_current {
                        swapped = true;
                    } else {
                        working_order.swap(i + 1, i + 2);
                    }
                }

                if !swapped {
                    break;
                }
            }

            let score = self.calculate_total_score(graph, &working_order);

            if score > best_score {
                best_score = score;
                best_order.clone_from(&working_order);
            }
        }

        best_order
    }

    #[inline]
    fn calculate_window_cost(
        &self,
        graph: &HashMap<ObjectId, HashMap<ObjectId, i32>>,
        order: &[ObjectId],
        i: usize,
    ) -> i32 {
        let a = &order[i];
        let b = &order[i + 1];
        let c = &order[i + 2];
        let d = &order[i + 3];

        graph.get(b).and_then(|e| e.get(a)).copied().unwrap_or(0)
            + graph.get(c).and_then(|e| e.get(b)).copied().unwrap_or(0)
            + graph.get(d).and_then(|e| e.get(c)).copied().unwrap_or(0)
    }

    #[inline]
    fn calculate_total_score(
        &self,
        graph: &HashMap<ObjectId, HashMap<ObjectId, i32>>,
        order: &[ObjectId],
    ) -> i32 {
        order
            .windows(2)
            .map(|pair| {
                graph
                    .get(&pair[1])
                    .and_then(|edges| edges.get(&pair[0]))
                    .copied()
                    .unwrap_or(0)
            })
            .sum()
    }
}
