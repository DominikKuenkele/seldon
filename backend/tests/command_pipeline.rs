mod common;

use common::{add_item, command_handler, create_basket, create_shop, execute, setup};
use shopping::entities::command::{Command, CommandOutcome, RejectionCode};
use uuid::Uuid;

fn rejection_code(outcome: &CommandOutcome) -> Option<RejectionCode> {
    match outcome {
        CommandOutcome::Rejected { code, .. } => Some(*code),
        CommandOutcome::Accepted => None,
    }
}

#[tokio::test]
async fn create_basket_is_idempotent_on_replayed_command_id() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);

    let command_id = Uuid::new_v4();
    let basket_id = Uuid::new_v4();
    let create = Command::CreateBasket {
        basket_id,
        name: "Groceries".to_string(),
    };

    let first = handler.execute(user_id, command_id, &create).await.unwrap();
    let second = handler.execute(user_id, command_id, &create).await.unwrap();

    assert_eq!(first, CommandOutcome::Accepted);
    assert_eq!(first, second, "a replay must return the stored outcome");

    let basket_count: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM basket_members WHERE basket_id = $1 AND user_id = $2")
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
    let handler = command_handler(&pool);

    let basket_id = Uuid::new_v4();
    create_basket(&handler, user_id, basket_id).await;
    let basket_item_id = Uuid::new_v4();
    add_item(&handler, user_id, basket_id, basket_item_id, "Milk", 1).await;

    let outcome = execute(
        &handler,
        user_id,
        Command::ConsumeBasketItem {
            basket_id,
            basket_item_id,
            shop_id: Uuid::new_v4(),
            expected_basket_version: 2,
            consumed_at_ms: 0,
        },
    )
    .await;

    assert_eq!(rejection_code(&outcome), Some(RejectionCode::ShopNotFound));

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
    let handler = command_handler(&pool);

    create_basket(&handler, user_id, Uuid::new_v4()).await;
    create_shop(&handler, user_id, Uuid::new_v4()).await;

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
        .map(|change| change.cursor)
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
    let handler = command_handler(&pool);

    let basket_id = Uuid::new_v4();
    create_basket(&handler, user_id, basket_id).await;

    let basket_item_id = Uuid::new_v4();
    let outcome = execute(
        &handler,
        user_id,
        Command::AddBasketItem {
            basket_id,
            basket_item_id,
            item_name: "Milk".to_string(),
            expected_basket_version: 999,
        },
    )
    .await;

    assert_eq!(
        rejection_code(&outcome),
        Some(RejectionCode::VersionConflict)
    );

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

#[tokio::test]
async fn accepted_commands_notify_the_user_once_rejections_and_replays_do_not() {
    let (pool, user_id) = setup().await;
    let notifier = std::sync::Arc::new(common::RecordingNotifier::default());
    let handler = common::command_handler_with(&pool, notifier.clone());

    let command_id = Uuid::new_v4();
    let basket_id = Uuid::new_v4();
    let create = Command::CreateBasket {
        basket_id,
        name: "Groceries".to_string(),
    };
    handler.execute(user_id, command_id, &create).await.unwrap();
    assert_eq!(
        notifier.published(),
        vec![user_id],
        "accepted command notifies"
    );

    handler.execute(user_id, command_id, &create).await.unwrap();
    assert_eq!(
        notifier.published().len(),
        1,
        "a replay changes nothing, so no notification"
    );

    let stale = execute(
        &handler,
        user_id,
        Command::DeleteBasket {
            basket_id,
            expected_version: 999,
        },
    )
    .await;
    assert_eq!(rejection_code(&stale), Some(RejectionCode::VersionConflict));
    assert_eq!(
        notifier.published().len(),
        1,
        "a rejection changes nothing, so no notification"
    );
}
