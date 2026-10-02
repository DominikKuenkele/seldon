use std::{
    collections::{BTreeMap, BTreeSet, HashMap, HashSet},
    num::NonZeroU32,
    time::Duration,
};

use rand::seq::SliceRandom;
use rand::{SeedableRng, rngs::SmallRng};
use uuid::Uuid;

use crate::entities::ordering::{PrecedenceEdge, ShopConsumption};

const RANDOM_STARTS: u64 = 20;

pub const TRIP_GAP: Duration = Duration::from_mins(45);

/// Bound the pairs a solve weighs under the command lock: with any decay, older trips
/// barely count, and no real trip comes close to the limit.
pub const MAX_CONSUMPTIONS: i64 = 20_000;
const MAX_TRIP_ITEMS: usize = 300;
/// Bounds the order, which every shop snapshot carries to every member on every purchase.
const MAX_ITEMS: usize = 1_000;

pub type Weights = BTreeMap<(Uuid, Uuid), f64>;

pub fn decay_rate(half_life_trips: Option<NonZeroU32>) -> f64 {
    half_life_trips.map_or(1.0, |trips| 0.5f64.powf(1.0 / f64::from(trips.get())))
}

pub struct Trip {
    pub started_at_ms: i64,
    pub items: Vec<Uuid>,
}

pub fn trips(consumptions: &[ShopConsumption]) -> Vec<Trip> {
    let mut trips: Vec<Trip> = Vec::new();
    let mut previous: Option<&ShopConsumption> = None;
    for consumption in consumptions {
        let continues_trip = previous.is_some_and(|previous| {
            previous.user_id == consumption.user_id
                && previous.basket_id == consumption.basket_id
                && u128::from(previous.consumed_at_ms.abs_diff(consumption.consumed_at_ms))
                    <= TRIP_GAP.as_millis()
        });
        match trips.last_mut() {
            Some(trip) if continues_trip => {
                if trip.items.len() < MAX_TRIP_ITEMS {
                    trip.items.push(consumption.item_id);
                }
            }
            _ => trips.push(Trip {
                started_at_ms: consumption.consumed_at_ms,
                items: vec![consumption.item_id],
            }),
        }
        previous = Some(consumption);
    }
    trips
}

#[tracing::instrument(
    skip_all,
    name = "graph.weights",
    fields(trips = trips.len(), pairs = tracing::field::Empty)
)]
pub fn weights(trips: &[Trip], decay_rate: f64) -> Weights {
    let mut chronological: Vec<&Trip> = trips.iter().collect();
    chronological.sort_by_key(|trip| trip.started_at_ms);
    let newest = chronological.len().saturating_sub(1);

    let mut weights = Weights::new();
    for (index, trip) in chronological.into_iter().enumerate() {
        let trips_since = i32::try_from(newest - index).unwrap_or(i32::MAX);
        let trip_weight = decay_rate.powi(trips_since);
        for (position, &before) in trip.items.iter().enumerate() {
            for &after in &trip.items[position + 1..] {
                if before != after {
                    *weights.entry((before, after)).or_default() += trip_weight;
                }
            }
        }
    }
    tracing::Span::current().record("pairs", weights.len());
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
    edges.sort_by(|a, b| {
        b.weight
            .total_cmp(&a.weight)
            .then((a.before_item_id, a.after_item_id).cmp(&(b.before_item_id, b.after_item_id)))
    });
    edges
}

/// Items beyond [`MAX_ITEMS`] that weren't bought for the longest time drop out, and
/// with them their place in the order.
pub fn considered(consumptions: &[ShopConsumption]) -> Vec<ShopConsumption> {
    let mut last_bought: HashMap<Uuid, i64> = HashMap::new();
    for consumption in consumptions {
        let last = last_bought
            .entry(consumption.item_id)
            .or_insert(consumption.consumed_at_ms);
        *last = (*last).max(consumption.consumed_at_ms);
    }
    if last_bought.len() <= MAX_ITEMS {
        return consumptions.to_vec();
    }
    let mut by_recency: Vec<(Uuid, i64)> = last_bought.into_iter().collect();
    by_recency.sort_by(|a, b| b.1.cmp(&a.1).then(a.0.cmp(&b.0)));
    let kept: HashSet<Uuid> = by_recency
        .into_iter()
        .take(MAX_ITEMS)
        .map(|(item_id, _)| item_id)
        .collect();
    consumptions
        .iter()
        .filter(|consumption| kept.contains(&consumption.item_id))
        .copied()
        .collect()
}

pub fn learned_order(consumptions: &[ShopConsumption], decay_rate: f64) -> Vec<Uuid> {
    let consumptions = considered(consumptions);
    let consumptions = consumptions.as_slice();
    // Fixed-seed shuffles need a stable input order.
    let nodes: BTreeSet<Uuid> = consumptions.iter().map(|c| c.item_id).collect();
    let nodes: Vec<Uuid> = nodes.into_iter().collect();
    solve(&weights(&trips(consumptions), decay_rate), &nodes)
}

#[tracing::instrument(
    skip_all,
    name = "graph.solve",
    fields(nodes = nodes.len(), pairs = weights.len(), conflicts = tracing::field::Empty)
)]
pub fn solve(weights: &Weights, nodes: &[Uuid]) -> Vec<Uuid> {
    let mut best: Option<(f64, Vec<Uuid>)> = None;
    for seed in 0..RANDOM_STARTS {
        let mut order = nodes.to_vec();
        order.shuffle(&mut SmallRng::seed_from_u64(seed));
        swap_neighbours_while_it_helps(weights, &mut order);
        let conflicts = conflicts(weights, &order);
        if best.as_ref().is_none_or(|(fewest, _)| conflicts < *fewest) {
            best = Some((conflicts, order));
        }
    }
    let (fewest_conflicts, order) = best.unwrap_or_default();
    tracing::Span::current().record("conflicts", fewest_conflicts);
    order
}

fn swap_neighbours_while_it_helps(weights: &Weights, order: &mut [Uuid]) {
    let weight = |before, after| weights.get(&(before, after)).copied().unwrap_or(0.0);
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

pub fn conflicts(weights: &Weights, order: &[Uuid]) -> f64 {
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
#[allow(clippy::float_cmp)]
mod tests {
    use super::*;

    fn items(count: usize) -> Vec<Uuid> {
        (0..count).map(|_| Uuid::new_v4()).collect()
    }

    fn in_order(trips: &[Vec<Uuid>]) -> Vec<Trip> {
        trips
            .iter()
            .zip(0..)
            .map(|(items, started_at_ms)| Trip {
                started_at_ms,
                items: items.clone(),
            })
            .collect()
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

        let items: Vec<Vec<Uuid>> = trips(&consumptions)
            .into_iter()
            .map(|trip| trip.items)
            .collect();
        assert_eq!(items, vec![vec![i[0], i[1]], vec![i[2]], vec![i[3], i[4]]]);
    }

    #[test]
    fn an_endless_trip_only_counts_its_first_items() {
        let (user, basket) = (Uuid::new_v4(), Uuid::new_v4());
        let consumptions: Vec<ShopConsumption> = items(MAX_TRIP_ITEMS + 50)
            .into_iter()
            .map(|item| consumption(user, basket, item, 0))
            .collect();

        let trips = trips(&consumptions);

        assert_eq!(trips.len(), 1);
        assert_eq!(trips[0].items.len(), MAX_TRIP_ITEMS);
    }

    #[test]
    fn only_the_most_recently_bought_items_are_ordered() {
        let (user, basket) = (Uuid::new_v4(), Uuid::new_v4());
        let i = items(MAX_ITEMS + 1);
        let consumptions: Vec<ShopConsumption> = i
            .iter()
            .zip(0..)
            .map(|(&item, trip)| consumption(user, basket, item, trip * 60))
            .collect();

        let order = learned_order(&consumptions, 1.0);

        assert_eq!(order.len(), MAX_ITEMS);
        assert!(
            !order.contains(&i[0]),
            "the longest unbought item drops out"
        );
    }

    #[test]
    fn every_pair_in_a_trip_counts_not_just_neighbours() {
        let i = items(3);
        let weights = weights(&in_order(&[vec![i[0], i[1], i[2]], vec![i[0], i[2]]]), 1.0);

        assert_eq!(weights[&(i[0], i[2])], 2.0);
        assert_eq!(weights[&(i[0], i[1])], 1.0);
        assert_eq!(weights.get(&(i[2], i[0])), None);
    }

    #[test]
    fn places_every_item_exactly_once() {
        let nodes = items(9);
        let weights = weights(
            &in_order(&[vec![nodes[3], nodes[1]], vec![nodes[6], nodes[2], nodes[8]]]),
            0.98,
        );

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

            assert_eq!(
                solve(&weights(&in_order(&trips), 0.98), &as_passed(&route)),
                route
            );
        }
    }

    #[test]
    fn the_usual_order_outweighs_an_occasional_detour() {
        let route = items(6);
        let mut trips = vec![route.clone(); 4];
        let mut detour = route.clone();
        detour.swap(1, 4);
        trips.push(detour);

        assert_eq!(
            solve(&weights(&in_order(&trips), 0.98), &as_passed(&route)),
            route
        );
    }

    #[test]
    fn recent_trips_outweigh_older_habits_as_they_fade() {
        let (first, second) = (Uuid::new_v4(), Uuid::new_v4());
        let old_habit = vec![first, second];
        let new_habit = vec![second, first];
        let history = in_order(&[
            old_habit.clone(),
            old_habit.clone(),
            old_habit,
            new_habit.clone(),
            new_habit,
        ]);
        let nodes = as_passed(&[first, second]);

        assert_eq!(solve(&weights(&history, 1.0), &nodes), vec![first, second]);
        assert_eq!(solve(&weights(&history, 0.5), &nodes), vec![second, first]);
    }

    #[test]
    fn a_trip_counts_half_after_its_half_life() {
        let rate = decay_rate(NonZeroU32::new(20));
        assert!((rate.powi(20) - 0.5).abs() < 1e-12);
        assert_eq!(decay_rate(None), 1.0);
    }

    #[test]
    fn same_history_gives_the_same_order() {
        let nodes = items(8);
        let weights = weights(
            &in_order(&[vec![nodes[5], nodes[0], nodes[3]], vec![nodes[7], nodes[3]]]),
            0.98,
        );

        assert_eq!(solve(&weights, &nodes), solve(&weights, &nodes));
    }
}
