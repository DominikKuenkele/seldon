#![allow(clippy::unwrap_used)]

mod common;

use std::{
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
    },
    time::Duration,
};

use common::{basket_version, command_handler, create_basket, setup, share};
use seldon::{
    domain::command::Handler,
    entities::{
        command::{Command, CommandOutcome, RejectionCode},
        membership::SharedEntity,
        sync::{Change, ChangedEntity},
    },
};
use uuid::Uuid;

#[tokio::test]
async fn members_racing_with_the_same_version_get_exactly_one_change_in() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let commands = Arc::new(command_handler(&pool));
    let basket = Uuid::new_v4();
    create_basket(&commands, alice, basket).await;
    share(&pool, SharedEntity::Basket(basket), alice, bob).await;

    let attempts = (0..8).map(|attempt| {
        let commands = commands.clone();
        let user = if attempt % 2 == 0 { alice } else { bob };
        tokio::spawn(async move {
            commands
                .execute(
                    user,
                    Uuid::new_v4(),
                    &Command::AddBasketItem {
                        basket_id: basket,
                        basket_item_id: Uuid::new_v4(),
                        item_name: format!("item {attempt}"),
                        amount: String::new(),
                        expected_basket_version: 1,
                    },
                )
                .await
                .unwrap()
        })
    });
    let outcomes = futures_util::future::join_all(attempts).await;

    let accepted = outcomes
        .iter()
        .filter(|outcome| *outcome.as_ref().unwrap() == CommandOutcome::Accepted)
        .count();
    let conflicts = outcomes
        .iter()
        .filter(|outcome| {
            matches!(
                outcome.as_ref().unwrap(),
                CommandOutcome::Rejected {
                    code: RejectionCode::VersionConflict,
                    ..
                }
            )
        })
        .count();
    assert_eq!((accepted, conflicts), (1, 7));
    assert_eq!(basket_version(&pool, basket).await, 2);
}

/// Adds `name`, retrying on version conflicts like a client rebasing would.
async fn add_until_accepted(
    commands: &Handler,
    pool: &sqlx::PgPool,
    user: Uuid,
    basket: Uuid,
    name: String,
) {
    loop {
        let outcome = commands
            .execute(
                user,
                Uuid::new_v4(),
                &Command::AddBasketItem {
                    basket_id: basket,
                    basket_item_id: Uuid::new_v4(),
                    item_name: name.clone(),
                    amount: String::new(),
                    expected_basket_version: basket_version(pool, basket).await,
                },
            )
            .await
            .unwrap();
        match outcome {
            CommandOutcome::Accepted => return,
            CommandOutcome::Rejected {
                code: RejectionCode::VersionConflict,
                ..
            } => {}
            other @ CommandOutcome::Rejected { .. } => panic!("unexpected {other:?}"),
        }
    }
}

async fn pull_everything(commands: &Handler, user: Uuid, mut cursor: i64) -> Vec<Change> {
    let mut changes = Vec::new();
    loop {
        let page = commands.pull_changes(user, cursor, 500).await.unwrap();
        changes.extend(page.changes);
        cursor = page.next_cursor;
        if !page.has_more {
            return changes;
        }
    }
}

#[tokio::test]
async fn members_pulling_during_concurrent_writes_never_miss_a_change() {
    let (pool, alice) = setup().await;
    let (_, bob) = setup().await;
    let (_, carol) = setup().await;
    let members = [alice, bob, carol];
    let commands = Arc::new(command_handler(&pool));
    let basket = Uuid::new_v4();
    create_basket(&commands, alice, basket).await;
    share(&pool, SharedEntity::Basket(basket), alice, bob).await;
    share(&pool, SharedEntity::Basket(basket), alice, carol).await;
    let tag = Uuid::new_v4().simple().to_string();

    let writing = Arc::new(AtomicBool::new(true));
    let readers: Vec<_> = members
        .iter()
        .map(|&member| {
            let commands = commands.clone();
            let writing = writing.clone();
            tokio::spawn(async move {
                let mut seen = Vec::new();
                let mut cursor = 0;
                loop {
                    let still_writing = writing.load(Ordering::SeqCst);
                    let page = commands.pull_changes(member, cursor, 500).await.unwrap();
                    cursor = page.next_cursor;
                    seen.extend(page.changes);
                    if !still_writing && !page.has_more {
                        return seen;
                    }
                    tokio::time::sleep(Duration::from_millis(1)).await;
                }
            })
        })
        .collect();

    let writers: Vec<_> = members
        .iter()
        .enumerate()
        .map(|(index, &member)| {
            let commands = commands.clone();
            let pool = pool.clone();
            let tag = tag.clone();
            tokio::spawn(async move {
                for item in 0..8 {
                    let name = format!("{tag} {index}-{item}");
                    add_until_accepted(&commands, &pool, member, basket, name).await;
                }
            })
        })
        .collect();
    for writer in writers {
        writer.await.unwrap();
    }
    writing.store(false, Ordering::SeqCst);

    for (reader, member) in readers.into_iter().zip(members) {
        let seen_live = reader.await.unwrap();
        let cursors = |changes: &[Change]| changes.iter().map(|c| c.cursor).collect::<Vec<_>>();
        assert_eq!(
            cursors(&seen_live),
            cursors(&pull_everything(&commands, member, 0).await),
            "an incremental puller must see exactly what a full re-pull sees"
        );

        let Some(ChangedEntity::Basket {
            snapshot: Some(latest),
            ..
        }) = seen_live.last().map(|c| &c.entity)
        else {
            panic!("the last change must be the basket");
        };
        assert_eq!(latest.items.len(), 24);
    }
}
