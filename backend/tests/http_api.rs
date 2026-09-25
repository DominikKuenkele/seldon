mod common;

use axum::{
    Router,
    body::{Body, to_bytes},
    http::{Request, StatusCode, header},
};
use prost::Message;
use serde_json::{Value, json};
use shopping::api::protocol::sync::{
    AddBasketItem, CommandEnvelope, CommandStatus, CreateBasket, PullChangesRequest,
    PullChangesResponse, PushCommandsRequest, PushCommandsResponse, change_envelope,
    command_envelope,
};
use tower::ServiceExt;
use uuid::Uuid;

async fn app() -> (Router, sqlx::PgPool) {
    let (pool, _) = common::setup().await;
    (common::router(pool.clone()), pool)
}

async fn send(app: &Router, request: Request<Body>) -> (StatusCode, Vec<u8>) {
    let response = app.clone().oneshot(request).await.unwrap();
    let status = response.status();
    let body = to_bytes(response.into_body(), usize::MAX).await.unwrap();
    (status, body.to_vec())
}

fn json_request(method: &str, uri: &str, session: Option<&str>, body: Value) -> Request<Body> {
    let mut request = Request::builder()
        .method(method)
        .uri(uri)
        .header(header::CONTENT_TYPE, "application/json");
    if let Some(session) = session {
        request = request.header("authorization", format!("Bearer {session}"));
    }
    request.body(Body::from(body.to_string())).unwrap()
}

fn get(uri: &str, session: Option<&str>) -> Request<Body> {
    let mut request = Request::builder().uri(uri);
    if let Some(session) = session {
        request = request.header("authorization", format!("Bearer {session}"));
    }
    request.body(Body::empty()).unwrap()
}

fn protobuf(uri: &str, session: &str, message: impl Message) -> Request<Body> {
    Request::builder()
        .method("POST")
        .uri(uri)
        .header(header::CONTENT_TYPE, "application/x-protobuf")
        .header("authorization", format!("Bearer {session}"))
        .body(Body::from(message.encode_to_vec()))
        .unwrap()
}

/// Registers a fresh account with a verified email and returns (email, session token).
async fn register(app: &Router, pool: &sqlx::PgPool) -> (String, String) {
    let email = format!("{}@http.test", Uuid::new_v4());
    let (status, body) = send(
        app,
        json_request(
            "POST",
            "/auth/register",
            None,
            json!({"email": email, "password": common::PASSWORD}),
        ),
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    let setup: Value = serde_json::from_slice(&body).unwrap();
    let (status, body) = send(
        app,
        json_request(
            "POST",
            "/auth/register/confirm",
            None,
            json!({
                "registration_id": setup["registration_id"],
                "code": common::totp_code(setup["secret"].as_str().unwrap(), 0),
            }),
        ),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED);
    let registered: Value = serde_json::from_slice(&body).unwrap();
    let user_id: Uuid = registered["user_id"].as_str().unwrap().parse().unwrap();
    common::mark_email_verified(pool, user_id).await;
    (email, registered["token"].as_str().unwrap().to_string())
}

fn envelope(command_id: &str, command: command_envelope::Command) -> CommandEnvelope {
    CommandEnvelope {
        command_id: command_id.to_string(),
        device_id: "http-test".to_string(),
        client_timestamp_ms: 0,
        command: Some(command),
    }
}

async fn create_basket(app: &Router, session: &str) -> String {
    let basket_id = Uuid::new_v4().to_string();
    let push = PushCommandsRequest {
        commands: vec![envelope(
            &Uuid::new_v4().to_string(),
            command_envelope::Command::CreateBasket(CreateBasket {
                basket_id: basket_id.clone(),
                name: "Weekly".to_string(),
            }),
        )],
    };
    let (status, _) = send(app, protobuf("/sync", session, push)).await;
    assert_eq!(status, StatusCode::OK);
    basket_id
}

#[tokio::test]
async fn protected_routes_reject_missing_and_unknown_sessions() {
    let (app, _) = app().await;
    let basket = Uuid::new_v4();
    for uri in [
        "/auth/me".to_string(),
        "/items/search?q=milk".to_string(),
        format!("/baskets/{basket}/members"),
    ] {
        for session in [None, Some("not-a-session")] {
            let (status, _) = send(&app, get(&uri, session)).await;
            assert_eq!(status, StatusCode::UNAUTHORIZED, "{uri} with {session:?}");
        }
    }
}

#[tokio::test]
async fn debug_views_are_hidden_from_regular_users_and_other_peoples_shops() {
    let (pool, _) = common::setup().await;
    let app = common::router(pool.clone());
    let (alice_email, alice) = register(&app, &pool).await;
    let (_, bob) = register(&app, &pool).await;
    let shop = Uuid::new_v4().to_string();
    let push = PushCommandsRequest {
        commands: vec![envelope(
            &Uuid::new_v4().to_string(),
            command_envelope::Command::CreateShop(shopping::api::protocol::sync::CreateShop {
                shop_id: shop.clone(),
                name: "Corner".to_string(),
            }),
        )],
    };
    send(&app, protobuf("/sync", &alice, push)).await;
    let graph = format!("/debug/shops/{shop}/graph");

    let (status, _) = send(&app, get(&graph, Some(&alice))).await;
    assert_eq!(
        status,
        StatusCode::NOT_FOUND,
        "regular users don't see debug views"
    );

    sqlx::query("UPDATE users SET is_debug = TRUE WHERE email = $1")
        .bind(&alice_email)
        .execute(&pool)
        .await
        .unwrap();
    let (status, _) = send(&app, get(&graph, Some(&alice))).await;
    assert_eq!(
        status,
        StatusCode::OK,
        "debug flag applies without a new login"
    );

    sqlx::query("UPDATE users SET is_debug = TRUE")
        .execute(&pool)
        .await
        .unwrap();
    let (status, _) = send(&app, get(&graph, Some(&bob))).await;
    assert_eq!(
        status,
        StatusCode::NOT_FOUND,
        "even debug users only see their own shops"
    );
}

#[tokio::test]
async fn only_members_can_manage_members() {
    let (app, pool) = app().await;
    let (_, alice) = register(&app, &pool).await;
    let (bob_email, bob) = register(&app, &pool).await;
    let basket = create_basket(&app, &alice).await;
    let members = format!("/baskets/{basket}/members");

    let (status, _) = send(&app, get(&members, Some(&bob))).await;
    assert_eq!(status, StatusCode::NOT_FOUND);
    let (status, _) = send(
        &app,
        json_request("POST", &members, Some(&bob), json!({"email": bob_email})),
    )
    .await;
    assert_eq!(status, StatusCode::NOT_FOUND, "no sharing yourself into it");

    let (status, _) = send(
        &app,
        json_request("POST", &members, Some(&alice), json!({"email": bob_email})),
    )
    .await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    let (status, body) = send(&app, get(&members, Some(&bob))).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(
        serde_json::from_slice::<Value>(&body)
            .unwrap()
            .as_array()
            .unwrap()
            .len(),
        2
    );
}

#[tokio::test]
async fn a_push_batch_reports_each_command_and_keeps_going_after_rejections() {
    let (app, pool) = app().await;
    let (_, session) = register(&app, &pool).await;
    let basket_id = Uuid::new_v4().to_string();
    let accepted_id = Uuid::new_v4().to_string();
    let push = PushCommandsRequest {
        commands: vec![
            envelope(
                &accepted_id,
                command_envelope::Command::CreateBasket(CreateBasket {
                    basket_id: basket_id.clone(),
                    name: "Weekly".to_string(),
                }),
            ),
            envelope(
                "not-a-uuid",
                command_envelope::Command::CreateBasket(CreateBasket {
                    basket_id: Uuid::new_v4().to_string(),
                    name: "Broken".to_string(),
                }),
            ),
            envelope(
                &Uuid::new_v4().to_string(),
                command_envelope::Command::AddBasketItem(AddBasketItem {
                    basket_id: basket_id.clone(),
                    basket_item_id: Uuid::new_v4().to_string(),
                    item_name: "Milk".to_string(),
                    expected_basket_version: 7,
                }),
            ),
            envelope(
                &Uuid::new_v4().to_string(),
                command_envelope::Command::AddBasketItem(AddBasketItem {
                    basket_id: basket_id.clone(),
                    basket_item_id: Uuid::new_v4().to_string(),
                    item_name: "Bread".to_string(),
                    expected_basket_version: 1,
                }),
            ),
        ],
    };

    let (status, body) = send(&app, protobuf("/sync", &session, push)).await;
    assert_eq!(status, StatusCode::OK);
    let results = PushCommandsResponse::decode(body.as_slice())
        .unwrap()
        .results;
    let outcomes: Vec<(i32, &str)> = results
        .iter()
        .map(|r| (r.status, r.rejection_code.as_str()))
        .collect();
    let accepted = CommandStatus::Accepted as i32;
    let rejected = CommandStatus::Rejected as i32;
    assert_eq!(
        outcomes,
        vec![
            (accepted, ""),
            (rejected, "invalid_command_id"),
            (rejected, "version_conflict"),
            (accepted, ""),
        ]
    );
    assert_eq!(results[0].command_id, accepted_id);

    let pull = PullChangesRequest {
        after_cursor: 0,
        limit: 100,
    };
    let (status, body) = send(&app, protobuf("/sync/changes", &session, pull)).await;
    assert_eq!(status, StatusCode::OK);
    let changes = PullChangesResponse::decode(body.as_slice())
        .unwrap()
        .changes;
    let Some(change_envelope::Change::Basket(latest)) = &changes.last().unwrap().change else {
        panic!("expected a basket change");
    };
    let snapshot = latest.snapshot.as_ref().unwrap();
    assert_eq!(snapshot.version, 2);
    assert_eq!(snapshot.member_count, 1);
    let names: Vec<&str> = snapshot.items.iter().map(|i| i.name.as_str()).collect();
    assert_eq!(names, vec!["Bread"]);
}

#[tokio::test]
async fn sign_in_attempts_are_rate_limited() {
    let (pool, _) = common::setup().await;
    let mut config = common::test_config();
    config.auth.requests_per_minute = 3;
    let di = common::di_with(
        pool,
        config,
        std::sync::Arc::new(common::RecordingMailer::default()),
    );
    let app = shopping::webserver::router(&di);
    let attempt = || {
        json_request(
            "POST",
            "/auth/login",
            None,
            json!({"email": "nobody@http.test", "password": "wrong password"}),
        )
    };

    for _ in 0..3 {
        assert_eq!(send(&app, attempt()).await.0, StatusCode::UNAUTHORIZED);
    }
    assert_eq!(send(&app, attempt()).await.0, StatusCode::TOO_MANY_REQUESTS);
}

#[tokio::test]
async fn browsers_may_send_the_session_header() {
    let (app, _) = app().await;
    let preflight = Request::builder()
        .method("OPTIONS")
        .uri("/auth/me")
        .header(header::ORIGIN, "http://localhost:8080")
        .header(header::ACCESS_CONTROL_REQUEST_METHOD, "GET")
        .header(header::ACCESS_CONTROL_REQUEST_HEADERS, "authorization")
        .body(Body::empty())
        .unwrap();

    let response = app.oneshot(preflight).await.unwrap();

    let allowed = response.headers()[header::ACCESS_CONTROL_ALLOW_HEADERS]
        .to_str()
        .unwrap()
        .to_lowercase();
    assert!(
        allowed
            .split(',')
            .any(|name| name.trim() == "authorization")
    );
}
