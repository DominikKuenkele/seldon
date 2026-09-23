mod common;

use common::{
    add_item, auth_handler, command_handler, consume, create_basket, create_shop, debug_handler,
    item_id_for, setup,
};
use uuid::Uuid;

#[tokio::test]
async fn verify_session_reports_the_users_debug_flag() {
    let (pool, user_id) = setup().await;
    let auth = auth_handler(&pool, 3600);

    let session_id = Uuid::new_v4().to_string();
    sqlx::query(
        "INSERT INTO sessions (id, user_id, expires_at) VALUES ($1, $2, NOW() + INTERVAL '1 hour')",
    )
    .bind(&session_id)
    .bind(user_id)
    .execute(&pool)
    .await
    .unwrap();

    let user = auth.verify_session(&session_id).await.unwrap().unwrap();
    assert_eq!(user.user_id, user_id);
    assert!(!user.is_debug, "users must not be debug users by default");

    sqlx::query("UPDATE users SET is_debug = TRUE WHERE id = $1")
        .bind(user_id)
        .execute(&pool)
        .await
        .unwrap();

    let user = auth.verify_session(&session_id).await.unwrap().unwrap();
    assert!(
        user.is_debug,
        "the flag must be read per request, not only at login"
    );
    assert!(auth.profile(user_id).await.unwrap().unwrap().is_debug);
}

#[tokio::test]
async fn shop_graph_exposes_order_edges_and_score() {
    let (pool, user_id) = setup().await;
    let commands = command_handler(&pool);
    let debug = debug_handler(&pool);

    let shop_id = Uuid::new_v4();
    create_shop(&commands, user_id, shop_id).await;
    let basket_id = Uuid::new_v4();
    create_basket(&commands, user_id, basket_id).await;
    let apples = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, apples, "Apples", 1).await;
    let bread = Uuid::new_v4();
    add_item(&commands, user_id, basket_id, bread, "Bread", 2).await;
    consume(&commands, user_id, basket_id, apples, shop_id, 3).await;
    consume(&commands, user_id, basket_id, bread, shop_id, 4).await;

    let apples_id = item_id_for(&pool, "Apples").await;
    let bread_id = item_id_for(&pool, "Bread").await;

    let graph = debug.shop_graph(user_id, shop_id).await.unwrap().unwrap();

    assert_eq!(graph.edges.len(), 1);
    assert_eq!(
        (
            graph.edges[0].from_item_id,
            graph.edges[0].to_item_id,
            graph.edges[0].weight
        ),
        (apples_id, bread_id, 1)
    );

    let nodes: Vec<(Uuid, Option<i32>, Option<&str>)> = graph
        .nodes
        .iter()
        .map(|n| (n.item_id, n.position, n.display_name.as_deref()))
        .collect();
    assert_eq!(
        nodes,
        vec![
            (apples_id, Some(0), Some("Apples")),
            (bread_id, Some(1), Some("Bread"))
        ]
    );
    assert_eq!(graph.score, 1, "score must reflect the stored order");

    let consumptions = debug
        .basket_consumptions(user_id, basket_id)
        .await
        .unwrap()
        .unwrap();
    let sequence: Vec<Uuid> = consumptions.iter().map(|c| c.item_id).collect();
    assert_eq!(
        sequence,
        vec![bread_id, apples_id],
        "newest consumption first"
    );
}

#[tokio::test]
async fn debug_views_are_scoped_to_the_owner() {
    let (pool, owner) = setup().await;
    let (_, other) = setup().await;
    let commands = command_handler(&pool);
    let debug = debug_handler(&pool);

    let shop_id = Uuid::new_v4();
    create_shop(&commands, owner, shop_id).await;
    let basket_id = Uuid::new_v4();
    create_basket(&commands, owner, basket_id).await;

    assert!(debug.shop_graph(other, shop_id).await.unwrap().is_none());
    assert!(
        debug
            .basket_consumptions(other, basket_id)
            .await
            .unwrap()
            .is_none()
    );
}
