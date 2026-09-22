use shopping::domain::{command, item};
use shopping::entities::protocol::sync::{
    AddBasketItem, ConsumeBasketItem, CreateBasket, CreateShop, command_envelope::Command,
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

fn envelope(command_id: Uuid, command: Command) -> shopping::entities::protocol::sync::CommandEnvelope {
    shopping::entities::protocol::sync::CommandEnvelope {
        command_id: command_id.to_string(),
        device_id: "test-device".to_string(),
        client_timestamp_ms: 0,
        command: Some(command),
    }
}

async fn create_basket(handler: &command::Handler, user_id: Uuid, basket_id: Uuid) {
    handler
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

async fn item_id_for(pool: &PgPool, name: &str) -> Uuid {
    sqlx::query_scalar("SELECT id FROM items WHERE canonical_name = $1")
        .bind(canonical_name(name))
        .fetch_one(pool)
        .await
        .unwrap()
}

#[tokio::test]
async fn search_excludes_items_only_another_user_has_used() {
    let (pool, user_a) = setup().await;
    let (_, user_b) = setup().await;
    let commands = command::Handler::new(pool.clone());
    let items = item::Handler::new(pool.clone());

    let basket_b = Uuid::new_v4();
    create_basket(&commands, user_b, basket_b).await;
    add_item(&commands, user_b, basket_b, Uuid::new_v4(), "Nutella", 1).await;

    let results = items.search(user_a, "nutel", None).await.unwrap();
    assert!(
        results.is_empty(),
        "user A must not see an item only user B has used"
    );
}

#[tokio::test]
async fn search_includes_items_the_user_has_used_active_or_historical() {
    let (pool, user_id) = setup().await;
    let commands = command::Handler::new(pool.clone());
    let items = item::Handler::new(pool.clone());

    let shop_id = Uuid::new_v4();
    commands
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

    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;

    // Active item.
    let milk_item_id = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, milk_item_id, "Milk", 1).await;

    // Historical (consumed) item.
    let bread_item_id = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, bread_item_id, "Bread", 2).await;
    let consume_result = commands
        .execute(
            user_id,
            &envelope(
                Uuid::new_v4(),
                Command::ConsumeBasketItem(ConsumeBasketItem {
                    basket_id: basket_id.to_string(),
                    basket_item_id: bread_item_id.to_string(),
                    shop_id: shop_id.to_string(),
                    expected_basket_version: 3,
                }),
            ),
        )
        .await
        .unwrap();
    assert_eq!(consume_result.status, 1, "ConsumeBasketItem must be accepted");

    let milk_results = items.search(user_id, "mil", None).await.unwrap();
    assert!(
        milk_results.iter().any(|i| i.name == "Milk"),
        "an active item the user added must be suggested"
    );

    let bread_results = items.search(user_id, "bre", None).await.unwrap();
    assert!(
        bread_results.iter().any(|i| i.name == "Bread"),
        "a historical (consumed) item the user used must still be suggested"
    );

    // Excluded when already active in the target basket.
    let milk_excluded = items
        .search(user_id, "mil", Some(basket_id))
        .await
        .unwrap();
    assert!(
        milk_excluded.iter().all(|i| i.name != "Milk"),
        "an item already active in the target basket must be excluded"
    );
}

#[tokio::test]
async fn delete_active_item_is_rejected_as_in_use() {
    let (pool, user_id) = setup().await;
    let commands = command::Handler::new(pool.clone());
    let items = item::Handler::new(pool.clone());

    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;
    let basket_item_id = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, basket_item_id, "Eggs", 1).await;

    let item_id = item_id_for(&pool, "Eggs").await;
    let outcome = items.delete(user_id, item_id).await.unwrap();
    assert_eq!(outcome, item::DeleteOutcome::InUse);

    let still_active: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM basket_items WHERE id = $1 AND removed_at IS NULL)",
    )
    .bind(basket_item_id)
    .fetch_one(&pool)
    .await
    .unwrap();
    assert!(still_active, "an in-use item must not be touched");
}

#[tokio::test]
async fn delete_historical_item_removes_it_and_cascades_history_without_touching_catalog() {
    let (pool, user_id) = setup().await;
    let commands = command::Handler::new(pool.clone());
    let items = item::Handler::new(pool.clone());

    let shop_id = Uuid::new_v4();
    commands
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
    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;
    let basket_item_id = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, basket_item_id, "Bread", 1).await;
    let consume_result = commands
        .execute(
            user_id,
            &envelope(
                Uuid::new_v4(),
                Command::ConsumeBasketItem(ConsumeBasketItem {
                    basket_id: basket_id.to_string(),
                    basket_item_id: basket_item_id.to_string(),
                    shop_id: shop_id.to_string(),
                    expected_basket_version: 2,
                }),
            ),
        )
        .await
        .unwrap();
    assert_eq!(consume_result.status, 1);

    let item_id = item_id_for(&pool, "Bread").await;

    let outcome = items.delete(user_id, item_id).await.unwrap();
    assert_eq!(outcome, item::DeleteOutcome::Deleted);

    let catalog_row_exists: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM items WHERE id = $1)")
        .bind(item_id)
        .fetch_one(&pool)
        .await
        .unwrap();
    assert!(
        catalog_row_exists,
        "the global items row must survive the user's own delete"
    );

    let basket_item_gone: bool =
        sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM basket_items WHERE id = $1)")
            .bind(basket_item_id)
            .fetch_one(&pool)
            .await
            .unwrap();
    assert!(!basket_item_gone, "the user's own basket_items row must be gone");

    let history_gone: bool = sqlx::query_scalar(
        "SELECT NOT EXISTS (SELECT 1 FROM consumption_history WHERE basket_item_id = $1)",
    )
    .bind(basket_item_id)
    .fetch_one(&pool)
    .await
    .unwrap();
    assert!(
        history_gone,
        "consumption_history must cascade away with the deleted basket_items row"
    );
}

#[tokio::test]
async fn delete_by_a_user_who_never_used_the_item_is_not_found_and_does_not_affect_others() {
    let (pool, user_a) = setup().await;
    let (_, user_b) = setup().await;
    let commands = command::Handler::new(pool.clone());
    let items = item::Handler::new(pool.clone());

    let basket_b = Uuid::new_v4();
    create_basket(&commands, user_b, basket_b).await;
    let basket_item_b = Uuid::new_v4();
    add_item(&commands, user_b, basket_b, basket_item_b, "Nutella", 1).await;

    let item_id = item_id_for(&pool, "Nutella").await;

    let outcome = items.delete(user_a, item_id).await.unwrap();
    assert_eq!(outcome, item::DeleteOutcome::NotFound);

    let b_still_has_it: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM basket_items WHERE id = $1 AND removed_at IS NULL)",
    )
    .bind(basket_item_b)
    .fetch_one(&pool)
    .await
    .unwrap();
    assert!(
        b_still_has_it,
        "a no-op delete by an unrelated user must not affect user B's data"
    );
}
