mod common;

use common::{add_item, command_handler, consume, create_basket, create_shop, execute, setup};
use seldon::entities::{
    command::{Command, CommandOutcome, RejectionCode},
    membership::SharedEntity,
    shop::ShopLocation,
    sync::LiveEntity,
};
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

    let basket_count: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM basket_members WHERE basket_id = $1 AND user_id = $2",
    )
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
async fn only_the_last_page_lists_what_the_user_has_now() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let kept = Uuid::new_v4();
    let deleted = Uuid::new_v4();
    let shop = Uuid::new_v4();
    create_basket(&handler, user_id, kept).await;
    add_item(&handler, user_id, kept, Uuid::new_v4(), "Milk", 1).await;
    create_basket(&handler, user_id, deleted).await;
    execute(
        &handler,
        user_id,
        Command::DeleteBasket {
            basket_id: deleted,
            expected_version: 1,
        },
    )
    .await;
    create_shop(&handler, user_id, shop).await;

    let first_page = handler.pull_changes(user_id, 0, 1).await.unwrap();
    let last_page = handler
        .pull_changes(user_id, first_page.next_cursor, 100)
        .await
        .unwrap();

    assert_eq!(first_page.live_entities, None);
    let mut live = last_page.live_entities.unwrap();
    live.sort_by_key(|live| live.version);
    assert_eq!(
        live,
        vec![
            LiveEntity {
                entity: SharedEntity::Shop(shop),
                version: 1,
                member_count: 1,
            },
            LiveEntity {
                entity: SharedEntity::Basket(kept),
                version: 2,
                member_count: 1,
            },
        ]
    );
}

#[tokio::test]
async fn sync_state_holds_the_live_entities_and_where_pulling_resumes() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let kept = Uuid::new_v4();
    let deleted = Uuid::new_v4();
    let shop = Uuid::new_v4();
    create_basket(&handler, user_id, kept).await;
    add_item(&handler, user_id, kept, Uuid::new_v4(), "Milk", 1).await;
    create_basket(&handler, user_id, deleted).await;
    execute(
        &handler,
        user_id,
        Command::DeleteBasket {
            basket_id: deleted,
            expected_version: 1,
        },
    )
    .await;
    create_shop(&handler, user_id, shop).await;

    let state = handler.sync_state(user_id).await.unwrap();

    assert_eq!(state.baskets.len(), 1);
    assert_eq!(state.baskets[0].id, kept);
    assert_eq!(state.baskets[0].version, 2);
    assert_eq!(state.baskets[0].items[0].name, "Milk");
    assert_eq!(state.shops.len(), 1);
    assert_eq!(state.shops[0].id, shop);
    let rest = handler
        .pull_changes(user_id, state.cursor, 100)
        .await
        .unwrap();
    assert!(
        rest.changes.is_empty(),
        "the state already covers the whole log"
    );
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
            amount: String::new(),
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

#[tokio::test]
async fn names_longer_than_the_limit_are_rejected() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let too_long = "x".repeat(201);
    let basket_id = Uuid::new_v4();
    create_basket(&handler, user_id, basket_id).await;

    let basket = execute(
        &handler,
        user_id,
        Command::CreateBasket {
            basket_id: Uuid::new_v4(),
            name: too_long.clone(),
        },
    )
    .await;
    let shop = execute(
        &handler,
        user_id,
        Command::CreateShop {
            shop_id: Uuid::new_v4(),
            name: "   ".to_string(),
        },
    )
    .await;
    let item = execute(
        &handler,
        user_id,
        Command::AddBasketItem {
            basket_id,
            basket_item_id: Uuid::new_v4(),
            item_name: too_long,
            amount: String::new(),
            expected_basket_version: 1,
        },
    )
    .await;

    assert_eq!(rejection_code(&basket), Some(RejectionCode::InvalidName));
    assert_eq!(rejection_code(&shop), Some(RejectionCode::InvalidName));
    assert_eq!(rejection_code(&item), Some(RejectionCode::InvalidItemName));
}

#[tokio::test]
async fn reusing_an_existing_id_is_rejected_instead_of_failing_the_push() {
    let (pool, user_id) = setup().await;
    let (_, other_user) = setup().await;
    let handler = command_handler(&pool);
    let (basket_id, shop_id, basket_item_id) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
    create_basket(&handler, user_id, basket_id).await;
    create_shop(&handler, user_id, shop_id).await;
    add_item(&handler, user_id, basket_id, basket_item_id, "Milk", 1).await;
    let other_basket = Uuid::new_v4();
    create_basket(&handler, other_user, other_basket).await;

    let basket = execute(
        &handler,
        other_user,
        Command::CreateBasket {
            basket_id,
            name: "Mine".to_string(),
        },
    )
    .await;
    let shop = execute(
        &handler,
        other_user,
        Command::CreateShop {
            shop_id,
            name: "Mine".to_string(),
        },
    )
    .await;
    let item = execute(
        &handler,
        other_user,
        Command::AddBasketItem {
            basket_id: other_basket,
            basket_item_id,
            item_name: "Bread".to_string(),
            amount: String::new(),
            expected_basket_version: 1,
        },
    )
    .await;

    for outcome in [basket, shop, item] {
        assert_eq!(rejection_code(&outcome), Some(RejectionCode::IdConflict));
    }
    let owners: Vec<Uuid> =
        sqlx::query_scalar("SELECT user_id FROM basket_members WHERE basket_id = $1")
            .bind(basket_id)
            .fetch_all(&pool)
            .await
            .unwrap();
    assert_eq!(owners, vec![user_id]);
}

#[tokio::test]
async fn rename_rejects_stale_versions_and_invalid_names_without_mutating() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let (basket_id, shop_id) = (Uuid::new_v4(), Uuid::new_v4());
    create_basket(&handler, user_id, basket_id).await;
    create_shop(&handler, user_id, shop_id).await;

    let stale_basket = execute(
        &handler,
        user_id,
        Command::RenameBasket {
            basket_id,
            name: "Weekly".to_string(),
            expected_version: 999,
        },
    )
    .await;
    let blank_basket = execute(
        &handler,
        user_id,
        Command::RenameBasket {
            basket_id,
            name: "   ".to_string(),
            expected_version: 1,
        },
    )
    .await;
    let stale_shop = execute(
        &handler,
        user_id,
        Command::RenameShop {
            shop_id,
            name: "Market".to_string(),
            expected_version: 999,
        },
    )
    .await;
    let unknown_shop = execute(
        &handler,
        user_id,
        Command::RenameShop {
            shop_id: Uuid::new_v4(),
            name: "Market".to_string(),
            expected_version: 1,
        },
    )
    .await;

    assert_eq!(
        rejection_code(&stale_basket),
        Some(RejectionCode::VersionConflict)
    );
    assert_eq!(
        rejection_code(&blank_basket),
        Some(RejectionCode::InvalidName)
    );
    assert_eq!(
        rejection_code(&stale_shop),
        Some(RejectionCode::VersionConflict)
    );
    assert_eq!(
        rejection_code(&unknown_shop),
        Some(RejectionCode::ShopNotFound)
    );
    let names: (String, String) = sqlx::query_as(
        "SELECT (SELECT name FROM baskets WHERE id = $1), (SELECT name FROM shops WHERE id = $2)",
    )
    .bind(basket_id)
    .bind(shop_id)
    .fetch_one(&pool)
    .await
    .unwrap();
    assert_eq!(names, ("Groceries".to_string(), "Corner Store".to_string()));
}

#[tokio::test]
async fn amounts_live_on_the_basket_item_and_can_be_replaced() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let basket_id = Uuid::new_v4();
    let flour = Uuid::new_v4();
    create_basket(&handler, user_id, basket_id).await;
    let added = execute(
        &handler,
        user_id,
        Command::AddBasketItem {
            basket_id,
            basket_item_id: flour,
            item_name: "Flour".to_string(),
            amount: " 500g ".to_string(),
            expected_basket_version: 1,
        },
    )
    .await;
    assert_eq!(added, CommandOutcome::Accepted);
    let amounts = async || {
        handler.sync_state(user_id).await.unwrap().baskets[0]
            .items
            .iter()
            .map(|item| (item.name.clone(), item.amount.clone()))
            .collect::<Vec<_>>()
    };
    assert_eq!(amounts().await, [("Flour".to_string(), "500g".to_string())]);

    let replaced = execute(
        &handler,
        user_id,
        Command::SetBasketItemAmount {
            basket_id,
            basket_item_id: flour,
            amount: "1kg".to_string(),
            expected_basket_version: 2,
        },
    )
    .await;
    assert_eq!(replaced, CommandOutcome::Accepted);
    assert_eq!(amounts().await, [("Flour".to_string(), "1kg".to_string())]);

    execute(
        &handler,
        user_id,
        Command::RemoveBasketItem {
            basket_id,
            basket_item_id: flour,
            expected_basket_version: 3,
        },
    )
    .await;
    add_item(&handler, user_id, basket_id, Uuid::new_v4(), "flour", 4).await;
    assert_eq!(
        amounts().await,
        [("flour".to_string(), String::new())],
        "re-adding takes the new amount, not the old one"
    );
    let item_count: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM items WHERE canonical_name = 'flour'")
            .fetch_one(&pool)
            .await
            .unwrap();
    assert_eq!(item_count, 1, "the amount never becomes part of the item");
}

#[tokio::test]
async fn set_amount_rejects_stale_versions_unknown_items_and_long_amounts() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let basket_id = Uuid::new_v4();
    let milk = Uuid::new_v4();
    create_basket(&handler, user_id, basket_id).await;
    add_item(&handler, user_id, basket_id, milk, "Milk", 1).await;
    let set =
        |basket_item_id, amount: &str, expected_basket_version| Command::SetBasketItemAmount {
            basket_id,
            basket_item_id,
            amount: amount.to_string(),
            expected_basket_version,
        };

    let stale = execute(&handler, user_id, set(milk, "2", 1)).await;
    let unknown = execute(&handler, user_id, set(Uuid::new_v4(), "2", 2)).await;
    let too_long = execute(&handler, user_id, set(milk, &"9".repeat(21), 2)).await;
    let too_long_on_add = execute(
        &handler,
        user_id,
        Command::AddBasketItem {
            basket_id,
            basket_item_id: Uuid::new_v4(),
            item_name: "Bread".to_string(),
            amount: "9".repeat(21),
            expected_basket_version: 2,
        },
    )
    .await;

    assert_eq!(rejection_code(&stale), Some(RejectionCode::VersionConflict));
    assert_eq!(
        rejection_code(&unknown),
        Some(RejectionCode::BasketItemNotFound)
    );
    assert_eq!(
        rejection_code(&too_long),
        Some(RejectionCode::InvalidAmount)
    );
    assert_eq!(
        rejection_code(&too_long_on_add),
        Some(RejectionCode::InvalidAmount)
    );
    let amount: String = sqlx::query_scalar("SELECT amount FROM basket_items WHERE id = $1")
        .bind(milk)
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(amount, "");
}

#[tokio::test]
async fn shop_location_is_set_cleared_and_survives_purchases() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let (basket, shop, milk) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
    create_shop(&handler, user_id, shop).await;
    create_basket(&handler, user_id, basket).await;
    add_item(&handler, user_id, basket, milk, "Milk", 1).await;
    let location = ShopLocation {
        latitude: 52.52,
        longitude: 13.405,
    };

    let conflicting = execute(
        &handler,
        user_id,
        Command::SetShopLocation {
            shop_id: shop,
            location: Some(location),
            expected_version: 999,
        },
    )
    .await;
    let set = execute(
        &handler,
        user_id,
        Command::SetShopLocation {
            shop_id: shop,
            location: Some(location),
            expected_version: 1,
        },
    )
    .await;
    let after_set = handler.sync_state(user_id).await.unwrap();
    consume(&handler, user_id, basket, milk, shop, 2).await;
    let after_purchase = handler.sync_state(user_id).await.unwrap();
    let cleared = execute(
        &handler,
        user_id,
        Command::SetShopLocation {
            shop_id: shop,
            location: None,
            expected_version: after_purchase.shops[0].version,
        },
    )
    .await;
    let after_clear = handler.sync_state(user_id).await.unwrap();

    assert_eq!(
        rejection_code(&conflicting),
        Some(RejectionCode::VersionConflict)
    );
    assert_eq!(set, CommandOutcome::Accepted);
    assert_eq!(after_set.shops[0].location, Some(location));
    assert_eq!(after_set.shops[0].version, 2);
    assert_eq!(after_purchase.shops[0].location, Some(location));
    assert_eq!(after_purchase.shops[0].ordered_item_ids.len(), 1);
    assert_eq!(cleared, CommandOutcome::Accepted);
    assert_eq!(after_clear.shops[0].location, None);
    assert_eq!(after_clear.shops[0].ordered_item_ids.len(), 1);
}

#[tokio::test]
async fn shop_location_of_an_unknown_shop_is_rejected() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);

    let outcome = execute(
        &handler,
        user_id,
        Command::SetShopLocation {
            shop_id: Uuid::new_v4(),
            location: None,
            expected_version: 1,
        },
    )
    .await;

    assert_eq!(rejection_code(&outcome), Some(RejectionCode::ShopNotFound));
}
