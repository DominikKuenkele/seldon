use std::{
    collections::{BTreeMap, BTreeSet, HashMap, HashSet},
    num::NonZeroU32,
    time::Duration,
};

use uuid::Uuid;

use crate::entities::ordering::{PrecedenceEdge, ShopConsumption};

/// Every pass strictly lowers the conflicts, so this only bounds the time under the
/// command lock.
const MAX_INSERTION_PASSES: usize = 100;
const IMPROVEMENT_EPSILON: f64 = 1e-9;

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

fn by_weight(trips: &[Trip], decay_rate: f64) -> Vec<(&Trip, f64)> {
    let mut chronological: Vec<&Trip> = trips.iter().collect();
    chronological.sort_by_key(|trip| trip.started_at_ms);
    let newest = chronological.len().saturating_sub(1);
    chronological
        .into_iter()
        .enumerate()
        .map(|(index, trip)| {
            let trips_since = i32::try_from(newest - index).unwrap_or(i32::MAX);
            (trip, decay_rate.powi(trips_since))
        })
        .collect()
}

#[tracing::instrument(
    skip_all,
    name = "graph.weights",
    fields(trips = trips.len(), pairs = tracing::field::Empty)
)]
pub fn weights(trips: &[Trip], decay_rate: f64) -> Weights {
    let mut weights = Weights::new();
    for (trip, trip_weight) in by_weight(trips, decay_rate) {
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
    let nodes: BTreeSet<Uuid> = consumptions.iter().map(|c| c.item_id).collect();
    let nodes: Vec<Uuid> = nodes.into_iter().collect();
    solve(&trips(&consumptions), decay_rate, &nodes)
}

#[tracing::instrument(
    skip_all,
    name = "graph.solve",
    fields(nodes = nodes.len(), pairs = tracing::field::Empty, conflicts = tracing::field::Empty)
)]
pub fn solve(trips: &[Trip], decay_rate: f64, nodes: &[Uuid]) -> Vec<Uuid> {
    let weights = weights(trips, decay_rate);
    let by_average = by_average_position(trips, decay_rate, nodes);
    let matrix = Matrix::new(&weights, &by_average);
    let mut ranked = fewest_before_first(&matrix);
    insert_while_it_helps(&matrix, &mut ranked);
    let order: Vec<Uuid> = ranked.into_iter().map(|index| by_average[index]).collect();
    let span = tracing::Span::current();
    span.record("pairs", weights.len());
    span.record("conflicts", conflicts(&weights, &order));
    order
}

/// Decides between orders the history can't tell apart, e.g. items never bought on the
/// same trip.
fn by_average_position(trips: &[Trip], decay_rate: f64, nodes: &[Uuid]) -> Vec<Uuid> {
    let mut sums: HashMap<Uuid, (f64, f64)> = HashMap::new();
    for (trip, trip_weight) in by_weight(trips, decay_rate) {
        let last = trip.items.len().saturating_sub(1);
        for (position, &item) in trip.items.iter().enumerate() {
            #[allow(clippy::cast_precision_loss)]
            let relative = if last == 0 {
                0.5
            } else {
                position as f64 / last as f64
            };
            let (weighted, total) = sums.entry(item).or_default();
            *weighted += relative * trip_weight;
            *total += trip_weight;
        }
    }
    let average = |item: &Uuid| {
        sums.get(item)
            .filter(|(_, total)| *total > 0.0)
            .map_or(1.0, |(weighted, total)| weighted / total)
    };
    let mut order = nodes.to_vec();
    order.sort_by(|a, b| average(a).total_cmp(&average(b)).then(a.cmp(b)));
    order
}

struct Matrix {
    count: usize,
    weights: Vec<f64>,
}

impl Matrix {
    fn new(weights: &Weights, items: &[Uuid]) -> Self {
        let count = items.len();
        let index: HashMap<Uuid, usize> = items
            .iter()
            .enumerate()
            .map(|(i, &item)| (item, i))
            .collect();
        let mut matrix = vec![0.0; count * count];
        for (&(before, after), &weight) in weights {
            if let (Some(&b), Some(&a)) = (index.get(&before), index.get(&after)) {
                matrix[b * count + a] = weight;
            }
        }
        Self {
            count,
            weights: matrix,
        }
    }

    fn weight(&self, before: usize, after: usize) -> f64 {
        self.weights[before * self.count + after]
    }
}

/// Without contradictions in the history, some item always has nothing left before it,
/// so the result has no conflicts. Ties go to the lower index.
fn fewest_before_first(matrix: &Matrix) -> Vec<usize> {
    let count = matrix.count;
    let mut weight_before: Vec<f64> = (0..count)
        .map(|item| (0..count).map(|other| matrix.weight(other, item)).sum())
        .collect();
    let mut placed = vec![false; count];
    let mut ranked = Vec::with_capacity(count);
    for _ in 0..count {
        let next = (0..count)
            .filter(|&item| !placed[item])
            .reduce(|best, item| {
                if weight_before[item] < weight_before[best] - IMPROVEMENT_EPSILON {
                    item
                } else {
                    best
                }
            })
            .unwrap_or_default();
        placed[next] = true;
        ranked.push(next);
        for (item, weight) in weight_before.iter_mut().enumerate() {
            *weight -= matrix.weight(next, item);
        }
    }
    ranked
}

/// Moves each item to the place that lowers the conflicts most. Unlike swapping
/// neighbours, an item can pass items it has no history with.
fn insert_while_it_helps(matrix: &Matrix, ranked: &mut Vec<usize>) {
    for _ in 0..MAX_INSERTION_PASSES {
        let mut moved = false;
        for item in 0..matrix.count {
            let from = ranked
                .iter()
                .position(|&other| other == item)
                .unwrap_or_default();
            let (mut best_change, mut best_to) = (0.0, from);
            let mut change = 0.0;
            for (to, &other) in ranked[..from].iter().enumerate().rev() {
                change += matrix.weight(other, item) - matrix.weight(item, other);
                if change < best_change - IMPROVEMENT_EPSILON {
                    (best_change, best_to) = (change, to);
                }
            }
            change = 0.0;
            for (to, &other) in ranked.iter().enumerate().skip(from + 1) {
                change += matrix.weight(item, other) - matrix.weight(other, item);
                if change < best_change - IMPROVEMENT_EPSILON {
                    (best_change, best_to) = (change, to);
                }
            }
            if best_to != from {
                ranked.remove(from);
                ranked.insert(best_to, item);
                moved = true;
            }
        }
        if !moved {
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

    fn shopped(trips: &[Vec<Uuid>]) -> Vec<ShopConsumption> {
        let (user, basket) = (Uuid::new_v4(), Uuid::new_v4());
        trips
            .iter()
            .zip(0..)
            .flat_map(|(trip, day)| {
                trip.iter().zip(0..).map(move |(&item, minute)| {
                    consumption(user, basket, item, day * 24 * 60 + minute)
                })
            })
            .collect()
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
        let trips = in_order(&[vec![nodes[3], nodes[1]], vec![nodes[6], nodes[2], nodes[8]]]);

        let mut order = solve(&trips, 0.98, &as_passed(&nodes));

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

            assert_eq!(solve(&in_order(&trips), 0.98, &as_passed(&route)), route);
        }
    }

    #[test]
    fn a_consistent_history_of_sparse_trips_has_no_conflicts() {
        use rand::{RngExt, SeedableRng, rngs::SmallRng};

        for seed in 0..10 {
            let mut rng = SmallRng::seed_from_u64(seed);
            let route = items(60);
            let trips: Vec<Vec<Uuid>> = (0..30)
                .map(|_| {
                    route
                        .iter()
                        .filter(|_| rng.random_bool(0.15))
                        .copied()
                        .collect()
                })
                .collect();
            let consumptions = shopped(&trips);

            let order = learned_order(&consumptions, 0.98);

            let weights = weights(&super::trips(&consumptions), 0.98);
            assert_eq!(conflicts(&weights, &order), 0.0, "seed {seed}");
        }
    }

    #[test]
    fn a_real_history_keeps_only_the_conflicts_it_contradicts_itself_with() {
        let trips = [
            "Mehl Kiwis Tomaten Karotten Paprika Hülsenfrüchte Marmelade Mozzarella Saft",
            "Olivenöl Oliven Mozzarella Chips Hartseife Flüssigseife",
            "Kiwis Zwiebeln Kartoffeln Petersilie Brot Zitronen Pilze Suppengemüse Tomaten \
             Chips Hafermilch Mozzarella Sahne Butter Gruyere Eier Brot",
            "Müsli Zwiebeln Knoblauch Tomaten Linsen Erbsen Lebkuchen Mozzarella Sagrotan Brot",
        ];
        let mut ids: HashMap<&str, Uuid> = HashMap::new();
        let trips: Vec<Vec<Uuid>> = trips
            .iter()
            .map(|trip| {
                trip.split_whitespace()
                    .map(|name| *ids.entry(name).or_insert_with(Uuid::new_v4))
                    .collect()
            })
            .collect();
        let consumptions = shopped(&trips);
        let rate = decay_rate(NonZeroU32::new(20));

        let order = learned_order(&consumptions, rate);

        let weights = weights(&super::trips(&consumptions), rate);
        let unavoidable: f64 = weights
            .iter()
            .map(|(&(before, after), &weight)| {
                weight.min(weights.get(&(after, before)).copied().unwrap_or(0.0))
            })
            .sum::<f64>()
            / 2.0;
        assert!((conflicts(&weights, &order) - unavoidable).abs() < 1e-9);
    }

    #[test]
    fn the_usual_order_outweighs_an_occasional_detour() {
        let route = items(6);
        let mut trips = vec![route.clone(); 4];
        let mut detour = route.clone();
        detour.swap(1, 4);
        trips.push(detour);

        assert_eq!(solve(&in_order(&trips), 0.98, &as_passed(&route)), route);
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

        assert_eq!(solve(&history, 1.0, &nodes), vec![first, second]);
        assert_eq!(solve(&history, 0.5, &nodes), vec![second, first]);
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
        let trips = in_order(&[vec![nodes[5], nodes[0], nodes[3]], vec![nodes[7], nodes[3]]]);

        assert_eq!(solve(&trips, 0.98, &nodes), solve(&trips, 0.98, &nodes));
    }
}
