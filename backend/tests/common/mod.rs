// Shared helpers for the integration test binaries in backend/tests/. Not
// every binary uses every helper here, since they're split by concern
// (command_pipeline, item_search, graph_ordering).
#![allow(dead_code)]

use shopping::domain::command;
use shopping::entities::protocol::sync::{
    AddBasketItem, CommandEnvelope, ConsumeBasketItem, CreateBasket, CreateShop,
    command_envelope::Command,
};
use shopping::libs::text::canonical_name;
use sqlx::PgPool;
use uuid::Uuid;

const DEFAULT_TEST_DATABASE_URL: &str = "postgres://shopping:shopping@localhost:5433/shopping";

/// Connects to the test database — `TEST_DATABASE_URL` if set (e.g. `task
/// test`'s disposable container), otherwise the local dev Postgres — and
/// returns a fresh, isolated user id for the calling test. Every table is
/// scoped by `owner_id`/`user_id`, so distinct random users never see each
/// other's rows even when tests run concurrently.
pub async fn setup() -> (PgPool, Uuid) {
    let database_url = std::env::var("TEST_DATABASE_URL")
        .unwrap_or_else(|_| DEFAULT_TEST_DATABASE_URL.to_string());

    let pool = shopping::libs::postgres::connect(&shopping::config::config::Postgres {
        database_url,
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

pub fn envelope(command_id: Uuid, command: Command) -> CommandEnvelope {
    CommandEnvelope {
        command_id: command_id.to_string(),
        device_id: "test-device".to_string(),
        client_timestamp_ms: 0,
        command: Some(command),
    }
}

pub async fn create_basket(handler: &command::Handler, user_id: Uuid, basket_id: Uuid) {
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
    assert_eq!(result.status, 1, "CreateBasket must be accepted");
}

pub async fn create_shop(handler: &command::Handler, user_id: Uuid, shop_id: Uuid) {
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
    assert_eq!(result.status, 1, "CreateShop must be accepted");
}

pub async fn add_item(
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

pub async fn consume(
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

pub async fn item_id_for(pool: &PgPool, name: &str) -> Uuid {
    sqlx::query_scalar("SELECT id FROM items WHERE canonical_name = $1")
        .bind(canonical_name(name))
        .fetch_one(pool)
        .await
        .unwrap()
}

pub async fn shop_order(pool: &PgPool, shop_id: Uuid) -> Vec<(Uuid, i32)> {
    sqlx::query_as(
        "SELECT item_id, position FROM shop_item_order WHERE shop_id = $1 ORDER BY position",
    )
    .bind(shop_id)
    .fetch_all(pool)
    .await
    .unwrap()
}
