#![allow(clippy::unwrap_used)]

mod common;

use std::sync::Arc;

use common::{
    RecordingNotifier, add_item, basket_version, command_handler, command_handler_with, consume,
    create_basket, create_shop, email_of, execute, item_handler, setup, share, sharing_handler,
};
use seldon::domain::sharing::SharingError;
use seldon::entities::{
    command::{Command, CommandOutcome, RejectionCode},
    membership::SharedEntity,
    shop::ShopLocation,
    sync::ChangedEntity,
};
use uuid::Uuid;

async fn latest_basket_state(
    handler: &seldon::domain::command::Handler,
    user_id: Uuid,
    basket_id: Uuid,
) -> Option<Option<Vec<String>>> {
    let page = handler.pull_changes(user_id, 0, 500).await.unwrap();
    page.changes
        .iter()
        .filter_map(|change| match &change.entity {
            ChangedEntity::Basket { id, snapshot, .. } if *id == basket_id => Some(
                snapshot
                    .as_ref()
                    .map(|s| s.items.iter().map(|i| i.name.clone()).collect()),
            ),
            _ => None,
        })
        .next_back()
}

#[tokio::test]
async fn members_share_a_basket_both_ways() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let commands = command_handler(&pool);

    let basket = Uuid::new_v4();
    create_basket(&commands, alice, basket).await;
    add_item(&commands, alice, basket, Uuid::new_v4(), "Milk", 1).await;
    share(&pool, SharedEntity::Basket(basket), alice, bob).await;

    assert_eq!(
        latest_basket_state(&commands, bob, basket).await,
        Some(Some(vec!["Milk".to_string()])),
        "the new member receives the current state"
    );

    add_item(&commands, bob, basket, Uuid::new_v4(), "Bread", 2).await;
    let both = Some(Some(vec!["Milk".to_string(), "Bread".to_string()]));
    assert_eq!(latest_basket_state(&commands, alice, basket).await, both);
    assert_eq!(latest_basket_state(&commands, bob, basket).await, both);
}

#[tokio::test]
async fn removed_member_gets_a_delete_and_loses_access() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let commands = command_handler(&pool);
    let sharing = sharing_handler(&pool);

    let basket = Uuid::new_v4();
    create_basket(&commands, alice, basket).await;
    share(&pool, SharedEntity::Basket(basket), alice, bob).await;
    sharing
        .remove(alice, SharedEntity::Basket(basket), bob)
        .await
        .unwrap();

    assert_eq!(
        latest_basket_state(&commands, bob, basket).await,
        Some(None),
        "the removed member's log ends with a delete"
    );
    let outcome = execute(
        &commands,
        bob,
        Command::AddBasketItem {
            basket_id: basket,
            basket_item_id: Uuid::new_v4(),
            item_name: "Eggs".to_string(),
            amount: String::new(),
            expected_basket_version: basket_version(&pool, basket).await,
        },
    )
    .await;
    assert!(matches!(
        outcome,
        CommandOutcome::Rejected {
            code: RejectionCode::BasketNotFound,
            ..
        }
    ));
    assert_eq!(
        latest_basket_state(&commands, alice, basket).await,
        Some(Some(vec![])),
        "the basket itself stays for the remaining member"
    );
}

#[tokio::test]
async fn last_member_leaving_deletes_the_basket() {
    let (pool, alice) = setup().await;
    let commands = command_handler(&pool);

    let basket = Uuid::new_v4();
    create_basket(&commands, alice, basket).await;
    sharing_handler(&pool)
        .remove(alice, SharedEntity::Basket(basket), alice)
        .await
        .unwrap();

    let deleted: bool =
        sqlx::query_scalar("SELECT deleted_at IS NOT NULL FROM baskets WHERE id = $1")
            .bind(basket)
            .fetch_one(&pool)
            .await
            .unwrap();
    assert!(deleted);
    assert_eq!(
        latest_basket_state(&commands, alice, basket).await,
        Some(None)
    );
}

#[tokio::test]
async fn delete_by_any_member_removes_it_for_everyone() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let commands = command_handler(&pool);

    let basket = Uuid::new_v4();
    create_basket(&commands, alice, basket).await;
    share(&pool, SharedEntity::Basket(basket), alice, bob).await;
    let outcome = execute(
        &commands,
        bob,
        Command::DeleteBasket {
            basket_id: basket,
            expected_version: 1,
        },
    )
    .await;
    assert_eq!(outcome, CommandOutcome::Accepted);

    assert_eq!(
        latest_basket_state(&commands, alice, basket).await,
        Some(None)
    );
    assert_eq!(
        latest_basket_state(&commands, bob, basket).await,
        Some(None)
    );
}

#[tokio::test]
async fn non_members_and_unknown_emails_are_rejected() {
    let (pool, alice) = setup().await;
    let (_, mallory) = setup().await;
    let commands = command_handler(&pool);
    let sharing = sharing_handler(&pool);

    let basket = SharedEntity::Basket(Uuid::new_v4());
    let SharedEntity::Basket(basket_id) = basket else {
        unreachable!()
    };
    create_basket(&commands, alice, basket_id).await;

    assert!(matches!(
        sharing.list(mallory, basket).await,
        Err(SharingError::NotFound)
    ));
    assert!(matches!(
        sharing.add(mallory, basket, &email_of(mallory)).await,
        Err(SharingError::NotFound)
    ));
    assert!(matches!(
        sharing.remove(mallory, basket, alice).await,
        Err(SharingError::NotFound)
    ));
    assert!(matches!(
        sharing.add(alice, basket, "nobody@example.test").await,
        Err(SharingError::UserNotFound)
    ));

    let members = sharing.list(alice, basket).await.unwrap();
    assert_eq!(members.len(), 1, "failed attempts change nothing");
    assert_eq!(members[0].user_id, alice);
}

#[tokio::test]
async fn every_member_is_notified_of_a_change() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let notifier = Arc::new(RecordingNotifier::default());
    let commands = command_handler_with(&pool, notifier.clone());

    let basket = Uuid::new_v4();
    create_basket(&commands, alice, basket).await;
    share(&pool, SharedEntity::Basket(basket), alice, bob).await;
    notifier.clear();

    add_item(&commands, bob, basket, Uuid::new_v4(), "Milk", 1).await;

    let mut published = notifier.published();
    published.sort();
    let mut expected = vec![alice, bob];
    expected.sort();
    assert_eq!(published, expected);
}

#[tokio::test]
async fn search_covers_accessible_baskets_only() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let (_, carol) = setup().await;
    let commands = command_handler(&pool);
    let items = item_handler(&pool);
    // Unique per run: the catalog is global and shared with other tests.
    let tag = Uuid::new_v4().simple().to_string()[..8].to_string();
    let name = |base: &str| format!("{base}{tag}");

    let shared_basket = Uuid::new_v4();
    create_basket(&commands, bob, shared_basket).await;
    add_item(
        &commands,
        bob,
        shared_basket,
        Uuid::new_v4(),
        &name("zbasket"),
        1,
    )
    .await;
    share(&pool, SharedEntity::Basket(shared_basket), bob, alice).await;

    let shop = Uuid::new_v4();
    create_shop(&commands, bob, shop).await;
    share(&pool, SharedEntity::Shop(shop), bob, alice).await;
    let private_basket = Uuid::new_v4();
    create_basket(&commands, bob, private_basket).await;
    let bought = Uuid::new_v4();
    add_item(&commands, bob, private_basket, bought, &name("zgraph"), 1).await;
    consume(&commands, bob, private_basket, bought, shop, 2).await;

    let carol_basket = Uuid::new_v4();
    create_basket(&commands, carol, carol_basket).await;
    add_item(
        &commands,
        carol,
        carol_basket,
        Uuid::new_v4(),
        &name("zcarol"),
        1,
    )
    .await;

    let found: Vec<String> = items
        .search(alice, "z", None)
        .await
        .unwrap()
        .into_iter()
        .map(|item| item.name)
        .filter(|found| found.ends_with(&tag))
        .collect();
    assert!(
        found.contains(&name("zbasket")),
        "shared basket item: {found:?}"
    );
    assert!(
        !found.contains(&name("zgraph")),
        "item from another member's private basket, bought at a shared shop: {found:?}"
    );
    assert!(!found.contains(&name("zcarol")), "unshared item: {found:?}");
}

#[tokio::test]
async fn search_uses_the_accessible_spelling_not_the_catalogs() {
    let (pool, alice) = setup().await;
    let (_, carol) = setup().await;
    let commands = command_handler(&pool);
    let tag = Uuid::new_v4().simple().to_string()[..8].to_string();

    let carol_basket = Uuid::new_v4();
    create_basket(&commands, carol, carol_basket).await;
    add_item(
        &commands,
        carol,
        carol_basket,
        Uuid::new_v4(),
        &format!("NUTELLA{tag}"),
        1,
    )
    .await;

    let alice_basket = Uuid::new_v4();
    create_basket(&commands, alice, alice_basket).await;
    add_item(
        &commands,
        alice,
        alice_basket,
        Uuid::new_v4(),
        &format!("nutella{tag}"),
        1,
    )
    .await;

    let names: Vec<String> = item_handler(&pool)
        .search(alice, &format!("nutella{tag}"), None)
        .await
        .unwrap()
        .into_iter()
        .map(|item| item.name)
        .collect();
    assert_eq!(names, vec![format!("nutella{tag}")]);
}

async fn latest_member_count(
    handler: &seldon::domain::command::Handler,
    user_id: Uuid,
    entity: SharedEntity,
) -> Option<i32> {
    let page = handler.pull_changes(user_id, 0, 500).await.unwrap();
    page.changes
        .iter()
        .filter_map(|change| match (&change.entity, entity) {
            (ChangedEntity::Basket { id, snapshot, .. }, SharedEntity::Basket(wanted))
                if *id == wanted =>
            {
                Some(snapshot.as_ref().map(|s| s.member_count))
            }
            (ChangedEntity::Shop { id, snapshot, .. }, SharedEntity::Shop(wanted))
                if *id == wanted =>
            {
                Some(snapshot.as_ref().map(|s| s.member_count))
            }
            _ => None,
        })
        .next_back()
        .flatten()
}

#[tokio::test]
async fn every_member_learns_the_member_count() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let commands = command_handler(&pool);

    let basket = SharedEntity::Basket(Uuid::new_v4());
    let SharedEntity::Basket(basket_id) = basket else {
        unreachable!()
    };
    let shop = SharedEntity::Shop(Uuid::new_v4());
    let SharedEntity::Shop(shop_id) = shop else {
        unreachable!()
    };
    create_basket(&commands, alice, basket_id).await;
    create_shop(&commands, alice, shop_id).await;
    assert_eq!(latest_member_count(&commands, alice, basket).await, Some(1));
    assert_eq!(latest_member_count(&commands, alice, shop).await, Some(1));

    share(&pool, basket, alice, bob).await;
    share(&pool, shop, alice, bob).await;
    for user in [alice, bob] {
        assert_eq!(latest_member_count(&commands, user, basket).await, Some(2));
        assert_eq!(latest_member_count(&commands, user, shop).await, Some(2));
    }

    let item = Uuid::new_v4();
    add_item(&commands, bob, basket_id, item, "Milk", 1).await;
    consume(&commands, bob, basket_id, item, shop_id, 2).await;
    assert_eq!(latest_member_count(&commands, alice, basket).await, Some(2));
    assert_eq!(latest_member_count(&commands, alice, shop).await, Some(2));

    sharing_handler(&pool)
        .remove(alice, basket, bob)
        .await
        .unwrap();
    assert_eq!(
        latest_member_count(&commands, alice, basket).await,
        Some(1),
        "the remaining member learns it's no longer shared"
    );
    assert_eq!(
        latest_member_count(&commands, bob, basket).await,
        None,
        "the removed member got a delete"
    );
}

#[tokio::test]
async fn contacts_are_the_people_you_share_something_with() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let (_, carol) = setup().await;
    let (_, stranger) = setup().await;
    let commands = command_handler(&pool);
    let sharing = sharing_handler(&pool);
    let (basket, shop) = (Uuid::new_v4(), Uuid::new_v4());
    create_basket(&commands, alice, basket).await;
    create_shop(&commands, alice, shop).await;
    share(&pool, SharedEntity::Basket(basket), alice, bob).await;
    share(&pool, SharedEntity::Shop(shop), alice, carol).await;
    let contacts_of = |user| {
        let sharing = &sharing;
        async move {
            let mut ids: Vec<Uuid> = sharing
                .contacts(user)
                .await
                .unwrap()
                .into_iter()
                .map(|member| member.user_id)
                .collect();
            ids.sort();
            ids
        }
    };
    let sorted = |mut ids: Vec<Uuid>| {
        ids.sort();
        ids
    };

    assert_eq!(contacts_of(alice).await, sorted(vec![bob, carol]));
    assert_eq!(contacts_of(bob).await, vec![alice]);
    assert!(contacts_of(stranger).await.is_empty());

    sharing
        .remove(alice, SharedEntity::Basket(basket), bob)
        .await
        .unwrap();
    assert_eq!(contacts_of(alice).await, vec![carol]);
}

/// Accounts from before one verified email meant one account.
async fn second_account_of(pool: &sqlx::PgPool, user_id: Uuid) -> Uuid {
    let twin = Uuid::new_v4();
    sqlx::query(
        "INSERT INTO users (id, kind, email, email_verified) VALUES ($1, 'oidc', $2, TRUE)",
    )
    .bind(twin)
    .bind(email_of(user_id).to_uppercase())
    .execute(pool)
    .await
    .unwrap();
    twin
}

#[tokio::test]
async fn sharing_with_your_own_email_is_refused() {
    let (pool, alice) = setup().await;
    let twin = second_account_of(&pool, alice).await;
    let commands = command_handler(&pool);
    let sharing = sharing_handler(&pool);
    let basket = Uuid::new_v4();
    create_basket(&commands, alice, basket).await;

    for email in [email_of(alice), email_of(alice).to_uppercase()] {
        assert!(matches!(
            sharing
                .add(alice, SharedEntity::Basket(basket), &email)
                .await,
            Err(SharingError::OwnEmail)
        ));
    }
    let members: Vec<Uuid> =
        sqlx::query_scalar("SELECT user_id FROM basket_members WHERE basket_id = $1")
            .bind(basket)
            .fetch_all(&pool)
            .await
            .unwrap();
    assert_eq!(
        members,
        vec![alice],
        "the second account isn't added either"
    );
    assert!(!members.contains(&twin));
}

#[tokio::test]
async fn your_other_accounts_are_no_contacts() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let twin = second_account_of(&pool, alice).await;
    let commands = command_handler(&pool);
    let sharing = sharing_handler(&pool);
    let basket = Uuid::new_v4();
    create_basket(&commands, alice, basket).await;
    share(&pool, SharedEntity::Basket(basket), alice, bob).await;
    sqlx::query("INSERT INTO basket_members (basket_id, user_id) VALUES ($1, $2)")
        .bind(basket)
        .bind(twin)
        .execute(&pool)
        .await
        .unwrap();

    let contacts: Vec<Uuid> = sharing
        .contacts(alice)
        .await
        .unwrap()
        .into_iter()
        .map(|member| member.user_id)
        .collect();

    assert_eq!(contacts, vec![bob]);
}

#[tokio::test]
async fn rename_by_any_member_reaches_everyone_and_keeps_the_contents() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let commands = command_handler(&pool);

    let (basket, shop, milk) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
    create_basket(&commands, alice, basket).await;
    create_shop(&commands, alice, shop).await;
    add_item(&commands, alice, basket, milk, "Milk", 1).await;
    add_item(&commands, alice, basket, Uuid::new_v4(), "Bread", 2).await;
    consume(&commands, alice, basket, milk, shop, 3).await;
    share(&pool, SharedEntity::Basket(basket), alice, bob).await;
    share(&pool, SharedEntity::Shop(shop), alice, bob).await;
    let shop_version: i64 = sqlx::query_scalar("SELECT version FROM shops WHERE id = $1")
        .bind(shop)
        .fetch_one(&pool)
        .await
        .unwrap();

    let renamed_basket = execute(
        &commands,
        bob,
        Command::RenameBasket {
            basket_id: basket,
            name: "  Weekly  ".to_string(),
            expected_version: basket_version(&pool, basket).await,
        },
    )
    .await;
    let renamed_shop = execute(
        &commands,
        bob,
        Command::RenameShop {
            shop_id: shop,
            name: "Market".to_string(),
            expected_version: shop_version,
        },
    )
    .await;
    assert_eq!(renamed_basket, CommandOutcome::Accepted);
    assert_eq!(renamed_shop, CommandOutcome::Accepted);

    for user in [alice, bob] {
        let page = commands.pull_changes(user, 0, 500).await.unwrap();
        let basket_snapshot = page
            .changes
            .iter()
            .filter_map(|change| match &change.entity {
                ChangedEntity::Basket { id, snapshot, .. } if *id == basket => snapshot.clone(),
                _ => None,
            })
            .next_back()
            .unwrap();
        let shop_snapshot = page
            .changes
            .iter()
            .filter_map(|change| match &change.entity {
                ChangedEntity::Shop { id, snapshot, .. } if *id == shop => snapshot.clone(),
                _ => None,
            })
            .next_back()
            .unwrap();
        assert_eq!(basket_snapshot.name, "Weekly");
        assert_eq!(
            basket_snapshot
                .items
                .iter()
                .map(|item| item.name.as_str())
                .collect::<Vec<_>>(),
            vec!["Bread"]
        );
        assert_eq!(shop_snapshot.name, "Market");
        assert_eq!(shop_snapshot.version, shop_version + 1);
        assert_eq!(
            shop_snapshot.ordered_item_ids.len(),
            1,
            "a rename must keep the learned order"
        );
        assert_eq!(shop_snapshot.member_count, 2);
    }
}

#[tokio::test]
async fn shop_location_set_by_one_member_reaches_everyone() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let commands = command_handler(&pool);
    let shop = Uuid::new_v4();
    create_shop(&commands, alice, shop).await;
    share(&pool, SharedEntity::Shop(shop), alice, bob).await;
    let location = ShopLocation {
        latitude: 48.137,
        longitude: 11.575,
    };
    let version = commands.sync_state(bob).await.unwrap().shops[0].version;

    let outcome = execute(
        &commands,
        bob,
        Command::SetShopLocation {
            shop_id: shop,
            location: Some(location),
            expected_version: version,
        },
    )
    .await;

    assert_eq!(outcome, CommandOutcome::Accepted);
    for user in [alice, bob] {
        let page = commands.pull_changes(user, 0, 500).await.unwrap();
        let latest = page
            .changes
            .iter()
            .filter_map(|change| match &change.entity {
                ChangedEntity::Shop { id, snapshot, .. } if *id == shop => snapshot.clone(),
                _ => None,
            })
            .next_back()
            .unwrap();
        assert_eq!(latest.location, Some(location));
        assert_eq!(latest.member_count, 2);
    }
}
