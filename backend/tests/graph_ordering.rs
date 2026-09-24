use std::collections::HashSet;

mod common;

use common::{
    add_item, command_handler, consume, consume_at, create_basket, create_shop, item_id_for, setup,
    share, shop_order, transitions,
};
use shopping::entities::membership::SharedEntity;
use shopping::entities::sync::ChangedEntity;
use uuid::Uuid;

#[tokio::test]
async fn first_ever_consumption_at_a_shop_gets_a_single_order_entry() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);

    let shop_id = Uuid::new_v4();
    create_shop(&handler, user_id, shop_id).await;
    let basket_id = Uuid::new_v4();
    create_basket(&handler, user_id, basket_id).await;
    let basket_item_id = Uuid::new_v4();
    add_item(&handler, user_id, basket_id, basket_item_id, "Milk", 1).await;
    consume(&handler, user_id, basket_id, basket_item_id, shop_id, 2).await;

    let milk_id = item_id_for(&pool, "Milk").await;
    let order = shop_order(&pool, shop_id).await;
    assert_eq!(
        order,
        vec![(milk_id, 0)],
        "a shop's very first consumption (no previous item, no edge) must still get an order entry"
    );
}

#[tokio::test]
async fn consuming_records_a_transition_edge_reinforced_across_baskets_at_the_same_shop() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);

    let shop_id = Uuid::new_v4();
    create_shop(&handler, user_id, shop_id).await;

    // Two independent baskets visiting the same shop, each buying Apples
    // then Bread. "Previous item" is scoped per basket (so basket 2 starts
    // fresh, no edge from basket 1's last item), but the transition graph
    // itself is scoped per shop, so the Apples->Bread edge must be the same
    // (shop, from, to) row reinforced to weight 2, not two separate rows.
    for _ in 0..2 {
        let basket_id = Uuid::new_v4();
        create_basket(&handler, user_id, basket_id).await;
        let apples = Uuid::new_v4();
        add_item(&handler, user_id, basket_id, apples, "Apples", 1).await;
        let bread = Uuid::new_v4();
        add_item(&handler, user_id, basket_id, bread, "Bread", 2).await;
        consume(&handler, user_id, basket_id, apples, shop_id, 3).await;
        consume(&handler, user_id, basket_id, bread, shop_id, 4).await;
    }

    let apples_id = item_id_for(&pool, "Apples").await;
    let bread_id = item_id_for(&pool, "Bread").await;

    let edges: Vec<(Uuid, Uuid, i32)> = sqlx::query_as(
        "SELECT from_item_id, to_item_id, weight FROM shop_item_transitions WHERE shop_id = $1",
    )
    .bind(shop_id)
    .fetch_all(&pool)
    .await
    .unwrap();

    assert_eq!(edges, vec![(apples_id, bread_id, 2)]);
}

#[tokio::test]
async fn shop_order_contains_exactly_every_item_ever_in_its_transitions() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);

    let shop_id = Uuid::new_v4();
    create_shop(&handler, user_id, shop_id).await;
    let basket_id = Uuid::new_v4();
    create_basket(&handler, user_id, basket_id).await;

    let apples = Uuid::new_v4();
    add_item(&handler, user_id, basket_id, apples, "Apples", 1).await;
    let bread = Uuid::new_v4();
    add_item(&handler, user_id, basket_id, bread, "Bread", 2).await;
    let cheese = Uuid::new_v4();
    add_item(&handler, user_id, basket_id, cheese, "Cheese", 3).await;
    consume(&handler, user_id, basket_id, apples, shop_id, 4).await;
    consume(&handler, user_id, basket_id, bread, shop_id, 5).await;
    consume(&handler, user_id, basket_id, cheese, shop_id, 6).await;

    let expected: HashSet<Uuid> = [
        item_id_for(&pool, "Apples").await,
        item_id_for(&pool, "Bread").await,
        item_id_for(&pool, "Cheese").await,
    ]
    .into_iter()
    .collect();

    let order = shop_order(&pool, shop_id).await;
    let actual: HashSet<Uuid> = order.iter().map(|(id, _)| *id).collect();
    assert_eq!(
        actual, expected,
        "every consumed item must appear exactly once"
    );

    let mut positions: Vec<i32> = order.iter().map(|(_, position)| *position).collect();
    positions.sort_unstable();
    assert_eq!(
        positions,
        vec![0, 1, 2],
        "positions must be a contiguous permutation with no gaps or duplicates"
    );
}

#[tokio::test]
async fn pull_changes_reflects_the_updated_shop_order_after_a_consume() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);

    let shop_id = Uuid::new_v4();
    create_shop(&handler, user_id, shop_id).await;
    let basket_id = Uuid::new_v4();
    create_basket(&handler, user_id, basket_id).await;
    let basket_item_id = Uuid::new_v4();
    add_item(&handler, user_id, basket_id, basket_item_id, "Milk", 1).await;
    consume(&handler, user_id, basket_id, basket_item_id, shop_id, 2).await;

    let milk_id = item_id_for(&pool, "Milk").await;

    let page = handler.pull_changes(user_id, 0, 100).await.unwrap();
    let snapshot = page
        .changes
        .iter()
        .filter_map(|c| match &c.entity {
            ChangedEntity::Shop { snapshot, .. } => Some(snapshot),
            _ => None,
        })
        .next_back()
        .expect("a shop change must have been recorded")
        .as_ref()
        .expect("an upsert must carry a snapshot");
    assert_eq!(snapshot.ordered_item_ids, vec![milk_id]);
}

fn now_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_millis() as i64
}

/// Unique item names per test run: the catalog is global and shared with
/// other tests, but edges are asserted by exact item ids.
fn unique(base: &str) -> String {
    format!("{base}-{}", Uuid::new_v4().simple())
}

#[tokio::test]
async fn members_shopping_one_basket_together_record_their_own_chains() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let handler = command_handler(&pool);

    let shop = Uuid::new_v4();
    create_shop(&handler, alice, shop).await;
    let basket = Uuid::new_v4();
    create_basket(&handler, alice, basket).await;
    share(&pool, SharedEntity::Shop(shop), alice, bob).await;
    share(&pool, SharedEntity::Basket(basket), alice, bob).await;

    let names = [unique("a1"), unique("a2"), unique("b1"), unique("b2")];
    let mut ids = Vec::new();
    for (index, name) in names.iter().enumerate() {
        let id = Uuid::new_v4();
        add_item(&handler, alice, basket, id, name, index as i64 + 1).await;
        ids.push(id);
    }
    // Alice takes the first half of the store, Bob the second, interleaved.
    let (a1, a2, b1, b2) = (ids[0], ids[1], ids[2], ids[3]);
    consume(&handler, alice, basket, a1, shop, 5).await;
    consume(&handler, bob, basket, b1, shop, 6).await;
    consume(&handler, alice, basket, a2, shop, 7).await;
    consume(&handler, bob, basket, b2, shop, 8).await;

    let item = |i: usize| item_id_for(&pool, &names[i]);
    let mut expected = vec![
        (item(0).await, item(1).await, 1),
        (item(2).await, item(3).await, 1),
    ];
    expected.sort();
    assert_eq!(
        transitions(&pool, shop).await,
        expected,
        "only a1→a2 and b1→b2, never edges across shoppers"
    );
}

#[tokio::test]
async fn no_edge_across_shops() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);

    let (first_shop, second_shop) = (Uuid::new_v4(), Uuid::new_v4());
    create_shop(&handler, user_id, first_shop).await;
    create_shop(&handler, user_id, second_shop).await;
    let basket = Uuid::new_v4();
    create_basket(&handler, user_id, basket).await;
    let (x, y) = (Uuid::new_v4(), Uuid::new_v4());
    add_item(&handler, user_id, basket, x, &unique("x"), 1).await;
    add_item(&handler, user_id, basket, y, &unique("y"), 2).await;

    consume(&handler, user_id, basket, x, first_shop, 3).await;
    consume(&handler, user_id, basket, y, second_shop, 4).await;

    assert!(transitions(&pool, first_shop).await.is_empty());
    assert!(transitions(&pool, second_shop).await.is_empty());
}

#[tokio::test]
async fn no_edge_after_a_long_pause() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);

    let shop = Uuid::new_v4();
    create_shop(&handler, user_id, shop).await;
    let basket = Uuid::new_v4();
    create_basket(&handler, user_id, basket).await;
    let names = [unique("p"), unique("q"), unique("r")];
    let mut ids = Vec::new();
    for (index, name) in names.iter().enumerate() {
        let id = Uuid::new_v4();
        add_item(&handler, user_id, basket, id, name, index as i64 + 1).await;
        ids.push(id);
    }

    let minute = 60_000;
    let start = now_ms() - 120 * minute;
    consume_at(&handler, user_id, basket, ids[0], shop, 4, start).await;
    // 46 minutes later: a new trip, no edge.
    consume_at(
        &handler,
        user_id,
        basket,
        ids[1],
        shop,
        5,
        start + 46 * minute,
    )
    .await;
    // 44 minutes after that: same trip, edge.
    consume_at(
        &handler,
        user_id,
        basket,
        ids[2],
        shop,
        6,
        start + 90 * minute,
    )
    .await;

    let q = item_id_for(&pool, &names[1]).await;
    let r = item_id_for(&pool, &names[2]).await;
    assert_eq!(transitions(&pool, shop).await, vec![(q, r, 1)]);
}

#[tokio::test]
async fn missing_or_future_consumption_time_falls_back_to_now() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);

    let shop = Uuid::new_v4();
    create_shop(&handler, user_id, shop).await;
    let basket = Uuid::new_v4();
    create_basket(&handler, user_id, basket).await;
    let (missing, future) = (Uuid::new_v4(), Uuid::new_v4());
    add_item(&handler, user_id, basket, missing, &unique("m"), 1).await;
    add_item(&handler, user_id, basket, future, &unique("f"), 2).await;

    let before = now_ms();
    consume_at(&handler, user_id, basket, missing, shop, 3, 0).await;
    consume_at(
        &handler,
        user_id,
        basket,
        future,
        shop,
        4,
        before + 86_400_000,
    )
    .await;
    let after = now_ms();

    let stored: Vec<i64> = sqlx::query_scalar(
        "SELECT (EXTRACT(EPOCH FROM consumed_at) * 1000)::BIGINT FROM consumption_history \
         WHERE basket_id = $1 ORDER BY sequence",
    )
    .bind(basket)
    .fetch_all(&pool)
    .await
    .unwrap();
    assert_eq!(stored.len(), 2);
    for consumed_at in stored {
        assert!(
            (before - 1_000..=after + 1_000).contains(&consumed_at),
            "{consumed_at} not within [{before}, {after}]"
        );
    }
}
