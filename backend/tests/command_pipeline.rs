mod common;

use common::{envelope, setup};
use shopping::domain::command;
use shopping::entities::protocol::sync::{
    AddBasketItem, ChangeEnvelope, ConsumeBasketItem, CreateBasket, CreateShop,
    command_envelope::Command,
};
use uuid::Uuid;

#[tokio::test]
async fn create_basket_is_idempotent_on_replayed_command_id() {
    let (pool, user_id) = setup().await;
    let handler = command::Handler::new(pool.clone());

    let command_id = Uuid::new_v4();
    let basket_id = Uuid::new_v4();
    let create = envelope(
        command_id,
        Command::CreateBasket(CreateBasket {
            basket_id: basket_id.to_string(),
            name: "Groceries".to_string(),
        }),
    );

    let first = handler.execute(user_id, &create).await.unwrap();
    let second = handler.execute(user_id, &create).await.unwrap();

    assert_eq!(first.status, second.status);
    assert_eq!(first.command_id, second.command_id);

    let basket_count: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM baskets WHERE id = $1 AND owner_id = $2")
            .bind(basket_id)
            .bind(user_id)
            .fetch_one(&pool)
            .await
            .unwrap();
    assert_eq!(
        basket_count, 1,
        "replaying the command must not duplicate the basket"
    );
}

#[tokio::test]
async fn consume_basket_item_rejects_without_mutating_when_shop_missing() {
    let (pool, user_id) = setup().await;
    let handler = command::Handler::new(pool.clone());

    let basket_id = Uuid::new_v4();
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

    let basket_item_id = Uuid::new_v4();
    handler
        .execute(
            user_id,
            &envelope(
                Uuid::new_v4(),
                Command::AddBasketItem(AddBasketItem {
                    basket_id: basket_id.to_string(),
                    basket_item_id: basket_item_id.to_string(),
                    item_name: "Milk".to_string(),
                    expected_basket_version: 1,
                }),
            ),
        )
        .await
        .unwrap();

    let missing_shop_id = Uuid::new_v4();
    let result = handler
        .execute(
            user_id,
            &envelope(
                Uuid::new_v4(),
                Command::ConsumeBasketItem(ConsumeBasketItem {
                    basket_id: basket_id.to_string(),
                    basket_item_id: basket_item_id.to_string(),
                    shop_id: missing_shop_id.to_string(),
                    expected_basket_version: 2,
                }),
            ),
        )
        .await
        .unwrap();

    assert_eq!(result.status, 2, "command must be rejected");
    assert_eq!(result.rejection_code, "shop_not_found");

    let still_present: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM basket_items WHERE id = $1 AND removed_at IS NULL)",
    )
    .bind(basket_item_id)
    .fetch_one(&pool)
    .await
    .unwrap();
    assert!(
        still_present,
        "a rejected command must not have removed the basket item"
    );
}

#[tokio::test]
async fn pull_changes_returns_ordered_changes_and_advances_cursor() {
    let (pool, user_id) = setup().await;
    let handler = command::Handler::new(pool.clone());

    let basket_id = Uuid::new_v4();
    let shop_id = Uuid::new_v4();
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
    handler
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

    let first_page = handler.pull_changes(user_id, 0, 1).await.unwrap();
    assert_eq!(first_page.changes.len(), 1);
    assert!(first_page.has_more);

    let second_page = handler
        .pull_changes(user_id, first_page.next_cursor, 10)
        .await
        .unwrap();
    assert_eq!(second_page.changes.len(), 1);
    assert!(!second_page.has_more);

    let cursors: Vec<i64> = first_page
        .changes
        .iter()
        .chain(second_page.changes.iter())
        .map(|change: &ChangeEnvelope| change.cursor)
        .collect();
    assert!(
        cursors.is_sorted(),
        "changes must be returned in cursor order"
    );

    let empty_page = handler
        .pull_changes(user_id, second_page.next_cursor, 10)
        .await
        .unwrap();
    assert!(empty_page.changes.is_empty());
    assert!(!empty_page.has_more);
}

#[tokio::test]
async fn add_basket_item_rejects_stale_expected_version_without_mutating() {
    let (pool, user_id) = setup().await;
    let handler = command::Handler::new(pool.clone());

    let basket_id = Uuid::new_v4();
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

    let basket_item_id = Uuid::new_v4();
    let result = handler
        .execute(
            user_id,
            &envelope(
                Uuid::new_v4(),
                Command::AddBasketItem(AddBasketItem {
                    basket_id: basket_id.to_string(),
                    basket_item_id: basket_item_id.to_string(),
                    item_name: "Milk".to_string(),
                    expected_basket_version: 999,
                }),
            ),
        )
        .await
        .unwrap();

    assert_eq!(result.status, 2, "stale version must be rejected");
    assert_eq!(result.rejection_code, "version_conflict");

    let item_count: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM basket_items WHERE id = $1 AND removed_at IS NULL",
    )
    .bind(basket_item_id)
    .fetch_one(&pool)
    .await
    .unwrap();
    assert_eq!(
        item_count, 0,
        "a rejected command must not mutate the basket"
    );
}
