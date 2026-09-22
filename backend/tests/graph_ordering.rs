use std::collections::HashSet;

use shopping::domain::command;
use shopping::entities::protocol::sync::{
    AddBasketItem, CommandEnvelope, ConsumeBasketItem, CreateBasket, CreateShop,
    command_envelope::Command,
};
use shopping::libs::text::canonical_name;
use sqlx::PgPool;
use uuid::Uuid;

const TEST_DATABASE_URL: &str = "postgres://shopping:shopping@localhost:5433/shopping";

/// Connects to the shared test database (migrations are idempotent) and
/// returns a fresh, isolated user id for the calling test. Every table is
/// scoped by `owner_id`/`user_id`, so distinct random users never see each
/// other's rows even when tests run concurrently.
async fn setup() -> (PgPool, Uuid) {
    let pool = shopping::libs::postgres::connect(&shopping::config::config::Postgres {
        database_url: TEST_DATABASE_URL.to_string(),
        max_connections: 5,
    })
    .await
    .expect("failed to connect to test database");

    let user_id = Uuid::new_v4();
    sqlx::query("INSERT INTO users (id, email, password_hash) VALUES ($1, $2, 'test-hash')")
        .bind(user_id)
        .bind(format!("{user_id}@example.test"))
        .execute(&pool)
        .await
        .expect("failed to insert test user");

    (pool, user_id)
}

fn envelope(command_id: Uuid, command: Command) -> CommandEnvelope {
    CommandEnvelope {
        command_id: command_id.to_string(),
        device_id: "test-device".to_string(),
        client_timestamp_ms: 0,
        command: Some(command),
    }
}

async fn create_shop(handler: &command::Handler, user_id: Uuid, shop_id: Uuid) {
    let result = handler
        .execute(
            user_id,
            &envelope(
                Uuid::new_v4(),
                Command::CreateShop(CreateShop {
                    shop_id: shop_id.to_string(),
                    name: "Corner Store".to_string(),
                }),
            ),
        )
        .await
        .unwrap();
    assert_eq!(result.status, 1);
}

async fn create_basket(handler: &command::Handler, user_id: Uuid, basket_id: Uuid) {
    let result = handler
        .execute(
            user_id,
            &envelope(
                Uuid::new_v4(),
                Command::CreateBasket(CreateBasket {
                    basket_id: basket_id.to_string(),
                    name: "Groceries".to_string(),
                }),
            ),
        )
        .await
        .unwrap();
    assert_eq!(result.status, 1);
}

async fn add_item(
    handler: &command::Handler,
    user_id: Uuid,
    basket_id: Uuid,
    basket_item_id: Uuid,
    name: &str,
    expected_basket_version: i64,
) {
    let result = handler
        .execute(
            user_id,
            &envelope(
                Uuid::new_v4(),
                Command::AddBasketItem(AddBasketItem {
                    basket_id: basket_id.to_string(),
                    basket_item_id: basket_item_id.to_string(),
                    item_name: name.to_string(),
                    expected_basket_version,
                }),
            ),
        )
        .await
        .unwrap();
    assert_eq!(result.status, 1, "AddBasketItem must be accepted");
}

async fn consume(
    handler: &command::Handler,
    user_id: Uuid,
    basket_id: Uuid,
    basket_item_id: Uuid,
    shop_id: Uuid,
    expected_basket_version: i64,
) {
    let result = handler
        .execute(
            user_id,
            &envelope(
                Uuid::new_v4(),
                Command::ConsumeBasketItem(ConsumeBasketItem {
                    basket_id: basket_id.to_string(),
                    basket_item_id: basket_item_id.to_string(),
                    shop_id: shop_id.to_string(),
                    expected_basket_version,
                }),
            ),
        )
        .await
        .unwrap();
    assert_eq!(result.status, 1, "ConsumeBasketItem must be accepted");
}

async fn item_id_for(pool: &PgPool, name: &str) -> Uuid {
    sqlx::query_scalar("SELECT id FROM items WHERE canonical_name = $1")
        .bind(canonical_name(name))
        .fetch_one(pool)
        .await
        .unwrap()
}

async fn shop_order(pool: &PgPool, shop_id: Uuid) -> Vec<(Uuid, i32)> {
    sqlx::query_as("SELECT item_id, position FROM shop_item_order WHERE shop_id = $1 ORDER BY position")
        .bind(shop_id)
        .fetch_all(pool)
        .await
        .unwrap()
}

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
