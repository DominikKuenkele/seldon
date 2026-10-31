mod common;

use common::{
    add_item, command_handler, consume, consume_at, create_basket, create_shop, execute,
    item_handler, item_id_for, setup,
};
use seldon::entities::{
    command::{Command, CommandOutcome},
    item::DeleteOutcome,
};
use uuid::Uuid;

#[tokio::test]
async fn search_excludes_items_only_another_user_has_used() {
    let (pool, user_a) = setup().await;
    let (_, user_b) = setup().await;
    let commands = command_handler(&pool);
    let items = item_handler(&pool);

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
    let commands = command_handler(&pool);
    let items = item_handler(&pool);

    let shop_id = Uuid::new_v4();
    create_shop(&commands, user_id, shop_id).await;

    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;

    let milk_item_id = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, milk_item_id, "Milk", 1).await;

    let bread_item_id = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, bread_item_id, "Bread", 2).await;
    consume(&commands, user_id, basket_id, bread_item_id, shop_id, 3).await;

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

    let milk_excluded = items.search(user_id, "mil", Some(basket_id)).await.unwrap();
    assert!(
        milk_excluded.iter().all(|i| i.name != "Milk"),
        "an item already active in the target basket must be excluded"
    );
}

fn names(suggestions: &[seldon::entities::item::ItemSuggestion]) -> Vec<&str> {
    suggestions.iter().map(|s| s.name.as_str()).collect()
}

#[tokio::test]
async fn search_ignores_umlauts_and_sharp_s_in_both_directions() {
    let (pool, user_id) = setup().await;
    let commands = command_handler(&pool);
    let items = item_handler(&pool);

    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;
    add_item(&commands, user_id, basket_id, Uuid::new_v4(), "Äpfel", 1).await;
    add_item(&commands, user_id, basket_id, Uuid::new_v4(), "Grieß", 2).await;
    add_item(
        &commands,
        user_id,
        basket_id,
        Uuid::new_v4(),
        "Apfelsaft",
        3,
    )
    .await;
    add_item(
        &commands,
        user_id,
        basket_id,
        Uuid::new_v4(),
        "Sossenbinder",
        4,
    )
    .await;

    let plain = items.search(user_id, "apfel", None).await.unwrap();
    assert!(names(&plain).contains(&"Äpfel"), "{plain:?}");
    let griess = items.search(user_id, "griess", None).await.unwrap();
    assert_eq!(names(&griess), ["Grieß"]);
    let umlaut = items.search(user_id, "äpfel", None).await.unwrap();
    assert!(names(&umlaut).contains(&"Apfelsaft"), "{umlaut:?}");
    let sosse = items.search(user_id, "soß", None).await.unwrap();
    assert_eq!(names(&sosse), ["Sossenbinder"]);
}

#[tokio::test]
async fn search_ignores_turkish_diacritics_in_both_directions() {
    let (pool, user_id) = setup().await;
    let commands = command_handler(&pool);
    let items = item_handler(&pool);

    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;
    add_item(
        &commands,
        user_id,
        basket_id,
        Uuid::new_v4(),
        "Çiğ köfte",
        1,
    )
    .await;
    add_item(
        &commands,
        user_id,
        basket_id,
        Uuid::new_v4(),
        "Kırmızı biber",
        2,
    )
    .await;
    add_item(&commands, user_id, basket_id, Uuid::new_v4(), "Seker", 3).await;

    let cig = items.search(user_id, "cig kofte", None).await.unwrap();
    assert_eq!(names(&cig), ["Çiğ köfte"]);
    let kirmizi = items.search(user_id, "kirmizi", None).await.unwrap();
    assert_eq!(names(&kirmizi), ["Kırmızı biber"]);
    let seker = items.search(user_id, "şeker", None).await.unwrap();
    assert_eq!(names(&seker), ["Seker"]);
}

#[tokio::test]
async fn search_matches_inside_words_after_name_starts() {
    let (pool, user_id) = setup().await;
    let commands = command_handler(&pool);
    let items = item_handler(&pool);

    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;
    add_item(
        &commands,
        user_id,
        basket_id,
        Uuid::new_v4(),
        "Hafermilch",
        1,
    )
    .await;
    add_item(&commands, user_id, basket_id, Uuid::new_v4(), "Milch", 2).await;

    let results = items.search(user_id, "milch", None).await.unwrap();
    assert_eq!(names(&results), ["Milch", "Hafermilch"]);
}

#[tokio::test]
async fn search_ranks_more_bought_items_first() {
    let (pool, user_id) = setup().await;
    let commands = command_handler(&pool);
    let items = item_handler(&pool);

    let shop_id = Uuid::new_v4();
    create_shop(&commands, user_id, shop_id).await;
    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;
    add_item(&commands, user_id, basket_id, Uuid::new_v4(), "Tee", 1).await;
    let teig = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, teig, "Teig", 2).await;
    consume(&commands, user_id, basket_id, teig, shop_id, 3).await;

    let results = items.search(user_id, "te", None).await.unwrap();
    assert_eq!(names(&results), ["Teig", "Tee"]);
}

#[tokio::test]
async fn delete_active_item_is_rejected_as_in_use() {
    let (pool, user_id) = setup().await;
    let commands = command_handler(&pool);
    let items = item_handler(&pool);

    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;
    let basket_item_id = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, basket_item_id, "Eggs", 1).await;

    let item_id = item_id_for(&pool, "Eggs").await;
    let outcome = items.delete(user_id, item_id).await.unwrap();
    assert_eq!(outcome, DeleteOutcome::InUse);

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
    let commands = command_handler(&pool);
    let items = item_handler(&pool);

    let shop_id = Uuid::new_v4();
    create_shop(&commands, user_id, shop_id).await;
    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;
    let basket_item_id = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, basket_item_id, "Bread", 1).await;
    consume(&commands, user_id, basket_id, basket_item_id, shop_id, 2).await;

    let item_id = item_id_for(&pool, "Bread").await;

    let outcome = items.delete(user_id, item_id).await.unwrap();
    assert_eq!(outcome, DeleteOutcome::Deleted);

    let catalog_row_exists: bool =
        sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM items WHERE id = $1)")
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
    assert!(
        !basket_item_gone,
        "the user's own basket_items row must be gone"
    );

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
    let commands = command_handler(&pool);
    let items = item_handler(&pool);

    let basket_b = Uuid::new_v4();
    create_basket(&commands, user_b, basket_b).await;
    let basket_item_b = Uuid::new_v4();
    add_item(&commands, user_b, basket_b, basket_item_b, "Nutella", 1).await;

    let item_id = item_id_for(&pool, "Nutella").await;

    let outcome = items.delete(user_a, item_id).await.unwrap();
    assert_eq!(outcome, DeleteOutcome::NotFound);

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

#[tokio::test]
async fn items_of_a_deleted_basket_are_neither_suggested_nor_in_use() {
    let (pool, user_id) = setup().await;
    let commands = command_handler(&pool);
    let items = item_handler(&pool);

    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;
    add_item(&commands, user_id, basket_id, Uuid::new_v4(), "Quince", 1).await;
    let outcome = execute(
        &commands,
        user_id,
        Command::DeleteBasket {
            basket_id,
            expected_version: 2,
        },
    )
    .await;
    assert_eq!(outcome, CommandOutcome::Accepted);

    assert!(
        items
            .search(user_id, "quin", None)
            .await
            .unwrap()
            .is_empty()
    );
    let item_id = item_id_for(&pool, "Quince").await;
    assert_eq!(
        items.delete(user_id, item_id).await.unwrap(),
        DeleteOutcome::NotFound
    );
}

#[tokio::test]
async fn basket_stats_count_purchase_days_and_stay_with_the_members() {
    let (pool, user_id) = setup().await;
    let (_, outsider) = setup().await;
    let commands = command_handler(&pool);
    let items = item_handler(&pool);
    let shop_id = Uuid::new_v4();
    create_shop(&commands, user_id, shop_id).await;
    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;

    let day_ms = 86_400_000;
    let now_ms = seldon::libs::time::now_ms();
    let mut version = 1;
    for days_ago in [21, 14, 7] {
        let milk = Uuid::new_v4();
        add_item(&commands, user_id, basket_id, milk, "Milk", version).await;
        consume_at(
            &commands,
            user_id,
            basket_id,
            milk,
            shop_id,
            version + 1,
            now_ms - days_ago * day_ms,
        )
        .await;
        version += 2;
    }

    let stats = items.basket_stats(user_id, basket_id).await.unwrap();
    assert_eq!(stats.items.len(), 1);
    let milk = &stats.items[0];
    assert_eq!(milk.name, "Milk");
    assert_eq!(milk.purchase_days, 3);
    assert!((milk.interval_days - 7.0).abs() < f64::EPSILON);
    assert_eq!(milk.shop_ids, [shop_id]);

    let foreign = items.basket_stats(outsider, basket_id).await.unwrap();
    assert!(
        foreign.items.is_empty(),
        "only members see a basket's history"
    );
}
