use std::collections::HashSet;

mod common;

use common::{add_item, consume, create_basket, create_shop, item_id_for, setup, shop_order};
use shopping::domain::command;
use uuid::Uuid;

#[tokio::test]
async fn first_ever_consumption_at_a_shop_gets_a_single_order_entry() {
    let (pool, user_id) = setup().await;
    let handler = command::Handler::new(pool.clone());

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
    let handler = command::Handler::new(pool.clone());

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
async fn shop_item_order_contains_exactly_every_item_ever_in_its_transitions() {
    let (pool, user_id) = setup().await;
    let handler = command::Handler::new(pool.clone());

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
    assert_eq!(actual, expected, "every consumed item must appear exactly once");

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
    let handler = command::Handler::new(pool.clone());

    let shop_id = Uuid::new_v4();
    create_shop(&handler, user_id, shop_id).await;
    let basket_id = Uuid::new_v4();
    create_basket(&handler, user_id, basket_id).await;
    let basket_item_id = Uuid::new_v4();
    add_item(&handler, user_id, basket_id, basket_item_id, "Milk", 1).await;
    consume(&handler, user_id, basket_id, basket_item_id, shop_id, 2).await;

    let milk_id = item_id_for(&pool, "Milk").await;

    let page = handler.pull_changes(user_id, 0, 100).await.unwrap();
    let shop_change = page
        .changes
        .iter()
        .filter_map(|c| match &c.change {
            Some(shopping::entities::protocol::sync::change_envelope::Change::Shop(shop)) => {
                Some(shop)
            }
            _ => None,
        })
        .next_back()
        .expect("a shop change must have been recorded");

    let snapshot = shop_change
        .snapshot
        .as_ref()
        .expect("an upsert must carry a snapshot");
    assert_eq!(snapshot.ordered_canonical_item_ids, vec![milk_id.to_string()]);
}
