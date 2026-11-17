mod common;

use common::{
    add_item, basket_version, command_handler, consume, create_basket, create_shop, execute, setup,
};
use seldon::{
    domain::command::Handler,
    entities::{
        command::{Command, CommandOutcome, RejectionCode},
        sync::ChangedEntity,
    },
};
use sqlx::PgPool;
use uuid::Uuid;

async fn add_with_amount(
    handler: &Handler,
    user_id: Uuid,
    basket_id: Uuid,
    basket_item_id: Uuid,
    name: &str,
    amount: &str,
    expected_basket_version: i64,
) {
    let outcome = execute(
        handler,
        user_id,
        Command::AddBasketItem {
            basket_id,
            basket_item_id,
            item_name: name.to_string(),
            amount: amount.to_string(),
            expected_basket_version,
        },
    )
    .await;
    assert_eq!(outcome, CommandOutcome::Accepted);
}

async fn move_item(
    handler: &Handler,
    pool: &PgPool,
    user_id: Uuid,
    source: Uuid,
    basket_item_id: Uuid,
    target: Uuid,
    target_basket_item_id: Uuid,
) -> CommandOutcome {
    execute(
        handler,
        user_id,
        Command::MoveBasketItem {
            source_basket_id: source,
            basket_item_id,
            expected_source_version: basket_version(pool, source).await,
            target_basket_id: target,
            target_basket_item_id,
            expected_target_version: basket_version(pool, target).await,
        },
    )
    .await
}

async fn items(handler: &Handler, user_id: Uuid, basket_id: Uuid) -> Vec<(Uuid, String, String)> {
    handler
        .sync_state(user_id)
        .await
        .expect("sync state must load")
        .baskets
        .into_iter()
        .find(|basket| basket.id == basket_id)
        .expect("the basket must be live")
        .items
        .into_iter()
        .map(|item| (item.id, item.name, item.amount))
        .collect()
}

async fn two_baskets(handler: &Handler, user_id: Uuid) -> (Uuid, Uuid) {
    let source = Uuid::new_v4();
    let target = Uuid::new_v4();
    create_basket(handler, user_id, source).await;
    create_basket(handler, user_id, target).await;
    (source, target)
}

#[tokio::test]
async fn a_moved_entry_leaves_the_source_and_arrives_under_its_new_id() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let (source, target) = two_baskets(&handler, user_id).await;
    let flour = Uuid::new_v4();
    add_with_amount(&handler, user_id, source, flour, "Flour", "500g", 1).await;
    let moved = Uuid::new_v4();

    let outcome = move_item(&handler, &pool, user_id, source, flour, target, moved).await;

    assert_eq!(outcome, CommandOutcome::Accepted);
    assert!(items(&handler, user_id, source).await.is_empty());
    assert_eq!(
        items(&handler, user_id, target).await,
        [(moved, "Flour".to_string(), "500g".to_string())]
    );
    assert_eq!(basket_version(&pool, source).await, 3);
    assert_eq!(basket_version(&pool, target).await, 2);
}

#[tokio::test]
async fn the_source_change_marks_the_entry_as_moved_not_removed() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let (source, target) = two_baskets(&handler, user_id).await;
    let milk = Uuid::new_v4();
    add_item(&handler, user_id, source, milk, "Milk", 1).await;

    move_item(
        &handler,
        &pool,
        user_id,
        source,
        milk,
        target,
        Uuid::new_v4(),
    )
    .await;

    let changes = handler.pull_changes(user_id, 0, 100).await.unwrap().changes;
    let moved_out = |basket: Uuid| {
        changes
            .iter()
            .filter_map(|change| match &change.entity {
                ChangedEntity::Basket { id, moved_out, .. } if *id == basket => {
                    Some(moved_out.clone())
                }
                _ => None,
            })
            .next_back()
            .unwrap()
    };
    assert_eq!(moved_out(source), [milk]);
    assert!(moved_out(target).is_empty());
}

#[tokio::test]
async fn purchase_history_stays_with_the_source_basket() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let (source, target) = two_baskets(&handler, user_id).await;
    let shop = Uuid::new_v4();
    create_shop(&handler, user_id, shop).await;
    let first = Uuid::new_v4();
    add_item(&handler, user_id, source, first, "Milk", 1).await;
    consume(&handler, user_id, source, first, shop, 2).await;
    let again = Uuid::new_v4();
    add_item(&handler, user_id, source, again, "Milk", 3).await;

    move_item(
        &handler,
        &pool,
        user_id,
        source,
        again,
        target,
        Uuid::new_v4(),
    )
    .await;

    let history: Vec<Uuid> =
        sqlx::query_scalar("SELECT basket_id FROM consumption_history WHERE user_id = $1")
            .bind(user_id)
            .fetch_all(&pool)
            .await
            .unwrap();
    assert_eq!(history, [source]);
}

#[tokio::test]
async fn moving_onto_an_existing_entry_merges_and_the_moved_amount_wins_unless_empty() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    for (moved_amount, existing_amount, merged_amount) in [
        ("2l", "1l", "2l"),
        ("2l", "", "2l"),
        ("", "1l", "1l"),
        ("", "", ""),
    ] {
        let (source, target) = two_baskets(&handler, user_id).await;
        let existing = Uuid::new_v4();
        add_with_amount(
            &handler,
            user_id,
            target,
            existing,
            "Milk",
            existing_amount,
            1,
        )
        .await;
        let milk = Uuid::new_v4();
        add_with_amount(&handler, user_id, source, milk, "milk", moved_amount, 1).await;

        let outcome = move_item(
            &handler,
            &pool,
            user_id,
            source,
            milk,
            target,
            Uuid::new_v4(),
        )
        .await;

        assert_eq!(outcome, CommandOutcome::Accepted);
        assert!(items(&handler, user_id, source).await.is_empty());
        assert_eq!(
            items(&handler, user_id, target).await,
            [(existing, "Milk".to_string(), merged_amount.to_string())],
            "moving {moved_amount:?} onto {existing_amount:?}"
        );
    }
}

#[tokio::test]
async fn moving_into_a_basket_that_once_had_the_item_revives_its_old_entry() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let (source, target) = two_baskets(&handler, user_id).await;
    let old = Uuid::new_v4();
    add_item(&handler, user_id, target, old, "Bread", 1).await;
    execute(
        &handler,
        user_id,
        Command::RemoveBasketItem {
            basket_id: target,
            basket_item_id: old,
            expected_basket_version: 2,
        },
    )
    .await;
    let bread = Uuid::new_v4();
    add_item(&handler, user_id, source, bread, "Bread", 1).await;
    let moved = Uuid::new_v4();

    let outcome = move_item(&handler, &pool, user_id, source, bread, target, moved).await;

    assert_eq!(outcome, CommandOutcome::Accepted);
    assert_eq!(
        items(&handler, user_id, target).await,
        [(moved, "Bread".to_string(), String::new())]
    );
}

#[tokio::test]
async fn a_rejected_move_changes_neither_basket() {
    let (pool, user_id) = setup().await;
    let handler = command_handler(&pool);
    let (source, target) = two_baskets(&handler, user_id).await;
    let milk = Uuid::new_v4();
    add_item(&handler, user_id, source, milk, "Milk", 1).await;
    let taken = Uuid::new_v4();
    add_item(&handler, user_id, target, taken, "Eggs", 1).await;
    let stranger = Uuid::new_v4();

    let cases = [
        (
            Command::MoveBasketItem {
                source_basket_id: source,
                basket_item_id: milk,
                expected_source_version: 1,
                target_basket_id: target,
                target_basket_item_id: Uuid::new_v4(),
                expected_target_version: 2,
            },
            RejectionCode::VersionConflict,
        ),
        (
            Command::MoveBasketItem {
                source_basket_id: source,
                basket_item_id: milk,
                expected_source_version: 2,
                target_basket_id: target,
                target_basket_item_id: Uuid::new_v4(),
                expected_target_version: 1,
            },
            RejectionCode::VersionConflict,
        ),
        (
            Command::MoveBasketItem {
                source_basket_id: source,
                basket_item_id: milk,
                expected_source_version: 2,
                target_basket_id: stranger,
                target_basket_item_id: Uuid::new_v4(),
                expected_target_version: 1,
            },
            RejectionCode::BasketNotFound,
        ),
        (
            Command::MoveBasketItem {
                source_basket_id: source,
                basket_item_id: Uuid::new_v4(),
                expected_source_version: 2,
                target_basket_id: target,
                target_basket_item_id: Uuid::new_v4(),
                expected_target_version: 2,
            },
            RejectionCode::BasketItemNotFound,
        ),
        (
            Command::MoveBasketItem {
                source_basket_id: source,
                basket_item_id: milk,
                expected_source_version: 2,
                target_basket_id: target,
                target_basket_item_id: taken,
                expected_target_version: 2,
            },
            RejectionCode::IdConflict,
        ),
    ];
    for (command, expected) in cases {
        let outcome = execute(&handler, user_id, command).await;

        assert!(
            matches!(outcome, CommandOutcome::Rejected { code, .. } if code == expected),
            "expected {expected:?}, got {outcome:?}"
        );
        assert_eq!(basket_version(&pool, source).await, 2);
        assert_eq!(basket_version(&pool, target).await, 2);
        assert_eq!(items(&handler, user_id, source).await.len(), 1);
        assert_eq!(items(&handler, user_id, target).await.len(), 1);
    }
}
