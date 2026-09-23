use std::collections::HashMap;

use rand::seq::SliceRandom;
use rand::{SeedableRng, rngs::SmallRng};
use uuid::Uuid;

use crate::entities::ordering::TransitionEdge;

/// Number of random restarts for the local search below. Cheap to raise if
/// results look under-optimized for shops with many distinct items; not
/// worth making configurable for a single small tuning knob.
const RANDOM_STARTS: u64 = 20;

/// Adjacency map in the shape `solve`/`total_score` expect:
/// `graph[to][from] = weight`.
pub fn adjacency(edges: &[TransitionEdge]) -> HashMap<Uuid, HashMap<Uuid, i32>> {
    let mut graph: HashMap<Uuid, HashMap<Uuid, i32>> = HashMap::new();
    for edge in edges {
        graph
            .entry(edge.to_item_id)
            .or_default()
            .insert(edge.from_item_id, edge.weight);
    }
    graph
}

/// Orders a shop's items to maximize adjacency to their learned
/// predecessors: a randomized multi-start local search (shuffle, then
/// repeatedly try swapping adjacent triples in a sliding window, keeping the
/// swap only if it improves the window's score, until no swap helps; keep
/// the best-scoring result across all restarts). `graph[to][from]` is the
/// number of times `to` was consumed right after `from`.
pub fn solve(graph: &HashMap<Uuid, HashMap<Uuid, i32>>, nodes: &[Uuid]) -> Vec<Uuid> {
    if nodes.is_empty() {
        return vec![];
    }

    let mut best_order = nodes.to_vec();
    let mut best_score = i32::MIN;
    let mut working_order = nodes.to_vec();

    for seed in 0..RANDOM_STARTS {
        let mut rng = SmallRng::seed_from_u64(seed);
        working_order.clone_from(&nodes.to_vec());
        working_order.shuffle(&mut rng);

        loop {
            let mut swapped = false;

            for i in 0..working_order.len().saturating_sub(3) {
                let cost_current = window_cost(graph, &working_order, i);

                working_order.swap(i + 1, i + 2);

                let cost_swapped = window_cost(graph, &working_order, i);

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

        let score = total_score(graph, &working_order);

        if score > best_score {
            best_score = score;
            best_order.clone_from(&working_order);
        }
    }

    best_order
}

#[inline]
fn window_cost(graph: &HashMap<Uuid, HashMap<Uuid, i32>>, order: &[Uuid], i: usize) -> i32 {
    let a = &order[i];
    let b = &order[i + 1];
    let c = &order[i + 2];
    let d = &order[i + 3];

    graph.get(b).and_then(|e| e.get(a)).copied().unwrap_or(0)
        + graph.get(c).and_then(|e| e.get(b)).copied().unwrap_or(0)
        + graph.get(d).and_then(|e| e.get(c)).copied().unwrap_or(0)
}

/// Sum of edge weights between adjacent items in `order`.
#[inline]
pub fn total_score(graph: &HashMap<Uuid, HashMap<Uuid, i32>>, order: &[Uuid]) -> i32 {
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
