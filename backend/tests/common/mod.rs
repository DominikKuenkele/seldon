// Shared helpers for the integration test binaries in backend/tests/. Not
// every binary uses every helper here, since they're split by concern
// (command_pipeline, item_search, graph_ordering).
#![allow(dead_code)]

use std::sync::{Arc, Mutex};

use shopping::domain::notification::{ChangeNotifier, ChangeSubscription};
use shopping::domain::{auth, command, debug, item, sharing};
use shopping::entities::command::{Command, CommandOutcome};
use shopping::entities::membership::SharedEntity;
use shopping::infrastructure::notification::InProcessChangeNotifier;
use shopping::infrastructure::postgres::{
    PgAuthRepository, PgCommandRepository, PgItemRepository, PgOrderingInsightsRepository,
};
use shopping::libs::text::canonical_name;
use sqlx::PgPool;
use uuid::Uuid;

const DEFAULT_TEST_DATABASE_URL: &str = "postgres://shopping:shopping@localhost:5433/shopping";

/// Connects to the test database — `TEST_DATABASE_URL` if set (e.g. `task
/// test`'s disposable container), otherwise the local dev Postgres — and
/// returns a fresh, isolated user id for the calling test. Every table is
/// scoped by membership or `user_id`, so distinct random users never see each
/// other's rows even when tests run concurrently.
pub async fn setup() -> (PgPool, Uuid) {
    let database_url = std::env::var("TEST_DATABASE_URL")
        .unwrap_or_else(|_| DEFAULT_TEST_DATABASE_URL.to_string());

    let pool = shopping::infrastructure::postgres::connect(&shopping::config::Postgres {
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

pub fn command_handler(pool: &PgPool) -> command::Handler {
    command_handler_with(pool, Arc::new(InProcessChangeNotifier::new()))
}

pub fn command_handler_with(pool: &PgPool, notifier: Arc<dyn ChangeNotifier>) -> command::Handler {
    command::Handler::new(Arc::new(PgCommandRepository::new(pool.clone())), notifier)
}

/// Records every `publish` instead of delivering it.
#[derive(Default)]
pub struct RecordingNotifier {
    pub published: Mutex<Vec<Uuid>>,
}

impl RecordingNotifier {
    pub fn published(&self) -> Vec<Uuid> {
        self.published.lock().unwrap().clone()
    }
}

impl ChangeNotifier for RecordingNotifier {
    fn publish(&self, user_id: Uuid) {
        self.published.lock().unwrap().push(user_id);
    }

    fn subscribe(&self, _user_id: Uuid) -> Box<dyn ChangeSubscription> {
        unimplemented!("not needed by tests")
    }
}

pub fn item_handler(pool: &PgPool) -> item::Handler {
    item::Handler::new(Arc::new(PgItemRepository::new(pool.clone())))
}

pub fn debug_handler(pool: &PgPool) -> debug::Handler {
    debug::Handler::new(Arc::new(PgOrderingInsightsRepository::new(pool.clone())))
}

pub fn sharing_handler(pool: &PgPool) -> sharing::Handler {
    sharing_handler_with(pool, Arc::new(InProcessChangeNotifier::new()))
}

pub fn sharing_handler_with(pool: &PgPool, notifier: Arc<dyn ChangeNotifier>) -> sharing::Handler {
    sharing::Handler::new(Arc::new(PgCommandRepository::new(pool.clone())), notifier)
}

/// The email `setup()` registers for a test user.
pub fn email_of(user_id: Uuid) -> String {
    format!("{user_id}@example.test")
}

/// Shares `entity` from `member` with `new_member`.
pub async fn share(pool: &PgPool, entity: SharedEntity, member: Uuid, new_member: Uuid) {
    sharing_handler(pool)
        .add(member, entity, &email_of(new_member))
        .await
        .expect("sharing must succeed");
}

/// Current version of a basket, straight from the database.
pub async fn basket_version(pool: &PgPool, basket_id: Uuid) -> i64 {
    sqlx::query_scalar("SELECT version FROM baskets WHERE id = $1")
        .bind(basket_id)
        .fetch_one(pool)
        .await
        .unwrap()
}

/// `(from, to, weight)` edges of a shop's graph.
pub async fn transitions(pool: &PgPool, shop_id: Uuid) -> Vec<(Uuid, Uuid, i32)> {
    sqlx::query_as(
        "SELECT from_item_id, to_item_id, weight FROM shop_item_transitions \
         WHERE shop_id = $1 ORDER BY from_item_id, to_item_id",
    )
    .bind(shop_id)
    .fetch_all(pool)
    .await
    .unwrap()
}

pub fn auth_handler(pool: &PgPool, session_ttl_seconds: i64) -> auth::Handler {
    auth::Handler::new(
        Arc::new(PgAuthRepository::new(pool.clone())),
        session_ttl_seconds,
    )
}

/// Executes `command` under a fresh command id.
pub async fn execute(
    handler: &command::Handler,
    user_id: Uuid,
    command: Command,
) -> CommandOutcome {
    handler
        .execute(user_id, Uuid::new_v4(), &command)
        .await
        .unwrap()
}

pub async fn create_basket(handler: &command::Handler, user_id: Uuid, basket_id: Uuid) {
    let outcome = execute(
        handler,
        user_id,
        Command::CreateBasket {
            basket_id,
            name: "Groceries".to_string(),
        },
    )
    .await;
    assert_eq!(
        outcome,
        CommandOutcome::Accepted,
        "CreateBasket must be accepted"
    );
}

pub async fn create_shop(handler: &command::Handler, user_id: Uuid, shop_id: Uuid) {
    let outcome = execute(
        handler,
        user_id,
        Command::CreateShop {
            shop_id,
            name: "Corner Store".to_string(),
        },
    )
    .await;
    assert_eq!(
        outcome,
        CommandOutcome::Accepted,
        "CreateShop must be accepted"
    );
}

pub async fn add_item(
    handler: &command::Handler,
    user_id: Uuid,
    basket_id: Uuid,
    basket_item_id: Uuid,
    name: &str,
    expected_basket_version: i64,
) {
    let outcome = execute(
        handler,
        user_id,
        Command::AddBasketItem {
            basket_id,
            basket_item_id,
            item_name: name.to_string(),
            expected_basket_version,
        },
    )
    .await;
    assert_eq!(
        outcome,
        CommandOutcome::Accepted,
        "AddBasketItem must be accepted"
    );
}

pub async fn consume(
    handler: &command::Handler,
    user_id: Uuid,
    basket_id: Uuid,
    basket_item_id: Uuid,
    shop_id: Uuid,
    expected_basket_version: i64,
) {
    consume_at(
        handler,
        user_id,
        basket_id,
        basket_item_id,
        shop_id,
        expected_basket_version,
        0,
    )
    .await;
}

/// Like `consume`, with an explicit client-side consumption time (ms since
/// epoch; 0 = now).
pub async fn consume_at(
    handler: &command::Handler,
    user_id: Uuid,
    basket_id: Uuid,
    basket_item_id: Uuid,
    shop_id: Uuid,
    expected_basket_version: i64,
    consumed_at_ms: i64,
) {
    let outcome = execute(
        handler,
        user_id,
        Command::ConsumeBasketItem {
            basket_id,
            basket_item_id,
            shop_id,
            expected_basket_version,
            consumed_at_ms,
        },
    )
    .await;
    assert_eq!(
        outcome,
        CommandOutcome::Accepted,
        "ConsumeBasketItem must be accepted"
    );
}

pub async fn item_id_for(pool: &PgPool, name: &str) -> Uuid {
    sqlx::query_scalar("SELECT id FROM items WHERE canonical_name = $1")
        .bind(canonical_name(name))
        .fetch_one(pool)
        .await
        .unwrap()
}

/// `(item_id, position)` from the shop's latest snapshot in the change log,
/// the only place the learned order is stored.
pub async fn shop_order(pool: &PgPool, shop_id: Uuid) -> Vec<(Uuid, i32)> {
    let order: Option<sqlx::types::Json<Vec<Uuid>>> = sqlx::query_scalar(
        "SELECT snapshot -> 'ordered_canonical_item_ids' FROM sync_changes \
         WHERE entity_type = 'shop' AND entity_id = $1 AND operation = 'upsert' \
         ORDER BY cursor DESC LIMIT 1",
    )
    .bind(shop_id)
    .fetch_optional(pool)
    .await
    .unwrap();
    order
        .map(|order| order.0)
        .unwrap_or_default()
        .into_iter()
        .enumerate()
        .map(|(position, item_id)| (item_id, position as i32))
        .collect()
}
