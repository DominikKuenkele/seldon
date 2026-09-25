use std::{
    collections::{BTreeSet, HashMap},
    time::Duration,
};

use rand::seq::SliceRandom;
use rand::{SeedableRng, rngs::SmallRng};
use uuid::Uuid;

use crate::entities::ordering::{PrecedenceEdge, ShopConsumption};

const RANDOM_STARTS: u64 = 20;

pub const TRIP_GAP: Duration = Duration::from_secs(45 * 60);

pub type Weights = HashMap<(Uuid, Uuid), i32>;

pub fn trips(consumptions: &[ShopConsumption]) -> Vec<Vec<Uuid>> {
    let mut trips: Vec<Vec<Uuid>> = Vec::new();
    let mut previous: Option<&ShopConsumption> = None;
    for consumption in consumptions {
        let continues_trip = previous.is_some_and(|previous| {
            previous.user_id == consumption.user_id
                && previous.basket_id == consumption.basket_id
                && previous.consumed_at_ms.abs_diff(consumption.consumed_at_ms)
                    <= TRIP_GAP.as_millis() as u64
        });
        match trips.last_mut() {
            Some(trip) if continues_trip => trip.push(consumption.item_id),
            _ => trips.push(vec![consumption.item_id]),
        }
        previous = Some(consumption);
    }
    trips
}

pub fn weights(trips: &[Vec<Uuid>]) -> Weights {
    let mut weights = Weights::new();
    for trip in trips {
        for (index, &before) in trip.iter().enumerate() {
            for &after in &trip[index + 1..] {
                if before != after {
                    *weights.entry((before, after)).or_default() += 1;
                }
            }
        }
    }
    weights
}

pub fn edges(weights: &Weights) -> Vec<PrecedenceEdge> {
    let mut edges: Vec<PrecedenceEdge> = weights
        .iter()
        .map(
            |(&(before_item_id, after_item_id), &weight)| PrecedenceEdge {
                before_item_id,
                after_item_id,
                weight,
            },
        )
        .collect();
    edges.sort_by_key(|edge| (-edge.weight, edge.before_item_id, edge.after_item_id));
    edges
}

pub fn learned_order(consumptions: &[ShopConsumption]) -> Vec<Uuid> {
    // Fixed-seed shuffles need a stable input order.
    let nodes: BTreeSet<Uuid> = consumptions.iter().map(|c| c.item_id).collect();
    let nodes: Vec<Uuid> = nodes.into_iter().collect();
    solve(&weights(&trips(consumptions)), &nodes)
}

pub fn solve(weights: &Weights, nodes: &[Uuid]) -> Vec<Uuid> {
    let mut best: Option<(i32, Vec<Uuid>)> = None;
    for seed in 0..RANDOM_STARTS {
        let mut order = nodes.to_vec();
        order.shuffle(&mut SmallRng::seed_from_u64(seed));
        swap_neighbours_while_it_helps(weights, &mut order);
        let conflicts = conflicts(weights, &order);
        if best.as_ref().is_none_or(|(fewest, _)| conflicts < *fewest) {
            best = Some((conflicts, order));
        }
    }
    best.map(|(_, order)| order).unwrap_or_default()
}

fn swap_neighbours_while_it_helps(weights: &Weights, order: &mut [Uuid]) {
    let weight = |before, after| weights.get(&(before, after)).copied().unwrap_or(0);
    loop {
        let mut swapped = false;
        for index in 0..order.len().saturating_sub(1) {
            let (first, second) = (order[index], order[index + 1]);
            if weight(second, first) > weight(first, second) {
                order.swap(index, index + 1);
                swapped = true;
            }
        }
        if !swapped {
            return;
        }
    }
}

pub fn conflicts(weights: &Weights, order: &[Uuid]) -> i32 {
    let position: HashMap<Uuid, usize> = order
        .iter()
        .enumerate()
        .map(|(index, &item)| (item, index))
        .collect();
    weights
        .iter()
        .filter(|((before, after), _)| {
            matches!(
                (position.get(before), position.get(after)),
                (Some(b), Some(a)) if b > a
            )
        })
        .map(|(_, &weight)| weight)
        .sum()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn items(count: usize) -> Vec<Uuid> {
        (0..count).map(|_| Uuid::new_v4()).collect()
    }

    fn as_passed(nodes: &[Uuid]) -> Vec<Uuid> {
        let mut sorted = nodes.to_vec();
        sorted.sort();
        sorted
    }

    fn consumption(user: Uuid, basket: Uuid, item: Uuid, minute: i64) -> ShopConsumption {
        ShopConsumption {
            user_id: user,
            basket_id: basket,
            item_id: item,
            consumed_at_ms: minute * 60_000,
        }
    }

    #[test]
    fn a_trip_ends_at_a_long_pause_or_another_shopper() {
        let (alice, bob, basket) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
        let i = items(5);
        let consumptions = [
            consumption(alice, basket, i[0], 0),
            consumption(alice, basket, i[1], 45),
            consumption(alice, basket, i[2], 91),
            consumption(bob, basket, i[3], 92),
            consumption(bob, basket, i[4], 93),
        ];

        assert_eq!(
            trips(&consumptions),
            vec![vec![i[0], i[1]], vec![i[2]], vec![i[3], i[4]]]
        );
    }

    #[test]
    fn every_pair_in_a_trip_counts_not_just_neighbours() {
        let i = items(3);
        let weights = weights(&[vec![i[0], i[1], i[2]], vec![i[0], i[2]]]);

        assert_eq!(weights[&(i[0], i[2])], 2);
        assert_eq!(weights[&(i[0], i[1])], 1);
        assert_eq!(weights.get(&(i[2], i[0])), None);
    }

    #[test]
    fn places_every_item_exactly_once() {
        let nodes = items(9);
        let weights = weights(&[vec![nodes[3], nodes[1]], vec![nodes[6], nodes[2], nodes[8]]]);

        let mut order = solve(&weights, &as_passed(&nodes));

        order.sort();
        assert_eq!(order, as_passed(&nodes));
    }

    #[test]
    fn learns_a_route_from_trips_that_each_cover_only_part_of_it() {
        for _ in 0..50 {
            let route = items(30);
            let trips: Vec<Vec<Uuid>> = (0..12)
                .map(|trip| {
                    route
                        .iter()
                        .enumerate()
                        .filter(|(index, _)| (index + trip) % 3 != 0)
                        .map(|(_, &item)| item)
                        .collect()
                })
                .collect();

            assert_eq!(solve(&weights(&trips), &as_passed(&route)), route);
        }
    }

    #[test]
    fn the_usual_order_outweighs_an_occasional_detour() {
        let route = items(6);
        let mut trips = vec![route.clone(); 4];
        let mut detour = route.clone();
        detour.swap(1, 4);
        trips.push(detour);

        assert_eq!(solve(&weights(&trips), &as_passed(&route)), route);
    }

    #[test]
    fn same_history_gives_the_same_order() {
        let nodes = items(8);
        let weights = weights(&[vec![nodes[5], nodes[0], nodes[3]], vec![nodes[7], nodes[3]]]);

        assert_eq!(solve(&weights, &nodes), solve(&weights, &nodes));
    }
}
