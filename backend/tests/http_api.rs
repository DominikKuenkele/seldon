#![allow(clippy::unwrap_used)]

mod common;

use axum::{
    Router,
    body::{Body, to_bytes},
    http::{Request, StatusCode, header},
};
use prost::Message;
use seldon::api::protocol::sync::{
    AddBasketItem, CommandEnvelope, CommandStatus, CreateBasket, PullChangesRequest,
    PullChangesResponse, PushCommandsRequest, PushCommandsResponse, change_envelope,
    command_envelope,
};
use serde_json::{Value, json};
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

async fn post_json(app: &Router, uri: &str, body: Value) -> (StatusCode, Value) {
    let (status, body) = send(app, json_request("POST", uri, None, body)).await;
    (status, serde_json::from_slice(&body).unwrap_or(Value::Null))
}

async fn register(app: &Router) -> (String, String) {
    let (email, token, _) = register_with_recovery_codes(app).await;
    (email, token)
}

/// Signs up with a password and an authenticator app over HTTP.
async fn register_with_recovery_codes(app: &Router) -> (String, String, Vec<String>) {
    let email = common::new_email("http");
    let (status, started) = post_json(app, "/api/auth/register", json!({"email": email})).await;
    assert_eq!(status, StatusCode::ACCEPTED);
    let code = common::mailer().last_code_for(&email).unwrap();
    let (status, _) = post_json(
        app,
        "/api/auth/register/email",
        json!({
            "registration_id": started["registration_id"],
            "code": code,
            "password": common::PASSWORD,
        }),
    )
    .await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    let (status, setup) = post_json(
        app,
        "/api/auth/register/authenticator",
        json!({"registration_id": started["registration_id"]}),
    )
    .await;
    assert_eq!(status, StatusCode::OK);
    let (status, registered) = post_json(
        app,
        "/api/auth/register/confirm",
        json!({
            "registration_id": started["registration_id"],
            "code": common::totp_code(setup["secret"].as_str().unwrap(), 0),
        }),
    )
    .await;
    assert_eq!(status, StatusCode::CREATED);
    let recovery_codes = registered["recovery_codes"]
        .as_array()
        .unwrap()
        .iter()
        .map(|code| code.as_str().unwrap().to_string())
        .collect();
    (
        email,
        registered["token"].as_str().unwrap().to_string(),
        recovery_codes,
    )
}

async fn post_authenticated(
    app: &Router,
    uri: &str,
    session: &str,
    body: Value,
) -> (StatusCode, Value) {
    let (status, body) = send(app, json_request("POST", uri, Some(session), body)).await;
    (status, serde_json::from_slice(&body).unwrap_or(Value::Null))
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
    let (status, _) = send(app, protobuf("/api/sync", session, push)).await;
    assert_eq!(status, StatusCode::OK);
    basket_id
}

#[tokio::test]
async fn protected_routes_reject_missing_and_unknown_sessions() {
    let (app, _) = app().await;
    let basket = Uuid::new_v4();
    for uri in [
        "/api/auth/me".to_string(),
        "/api/items/search?q=milk".to_string(),
        format!("/api/baskets/{basket}/members"),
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
    let (alice_email, alice) = register(&app).await;
    let (_, bob) = register(&app).await;
    let shop = Uuid::new_v4().to_string();
    let push = PushCommandsRequest {
        commands: vec![envelope(
            &Uuid::new_v4().to_string(),
            command_envelope::Command::CreateShop(seldon::api::protocol::sync::CreateShop {
                shop_id: shop.clone(),
                name: "Corner".to_string(),
            }),
        )],
    };
    send(&app, protobuf("/api/sync", &alice, push)).await;
    let graph = format!("/api/debug/shops/{shop}/graph");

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
    let (app, _) = app().await;
    let (_, alice) = register(&app).await;
    let (bob_email, bob) = register(&app).await;
    let basket = create_basket(&app, &alice).await;
    let members = format!("/api/baskets/{basket}/members");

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
    let (app, _) = app().await;
    let (_, session) = register(&app).await;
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
                    amount: String::new(),
                    expected_basket_version: 7,
                }),
            ),
            envelope(
                &Uuid::new_v4().to_string(),
                command_envelope::Command::AddBasketItem(AddBasketItem {
                    basket_id: basket_id.clone(),
                    basket_item_id: Uuid::new_v4().to_string(),
                    item_name: "Bread".to_string(),
                    amount: String::new(),
                    expected_basket_version: 1,
                }),
            ),
        ],
    };

    let (status, body) = send(&app, protobuf("/api/sync", &session, push)).await;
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
    let (status, body) = send(&app, protobuf("/api/sync/changes", &session, pull)).await;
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
    let di = common::di_with(pool, config, common::mailer());
    let app = seldon::webserver::router(&di);
    let attempt = || {
        json_request(
            "POST",
            "/api/auth/login",
            None,
            json!({"email": "nobody@http.test", "password": "wrong password"}),
        )
    };

    for _ in 0..3 {
        assert_eq!(send(&app, attempt()).await.0, StatusCode::UNAUTHORIZED);
    }
    assert_eq!(send(&app, attempt()).await.0, StatusCode::TOO_MANY_REQUESTS);
}

fn preflight(origin: &str) -> Request<Body> {
    Request::builder()
        .method("OPTIONS")
        .uri("/api/auth/me")
        .header(header::ORIGIN, origin)
        .header(header::ACCESS_CONTROL_REQUEST_METHOD, "GET")
        .header(header::ACCESS_CONTROL_REQUEST_HEADERS, "authorization")
        .body(Body::empty())
        .unwrap()
}

#[tokio::test]
async fn only_the_configured_web_app_may_call_from_a_browser() {
    let (app, _) = app().await;

    let own = app
        .clone()
        .oneshot(preflight("http://localhost:8080"))
        .await
        .unwrap();
    let allowed_headers = own.headers()[header::ACCESS_CONTROL_ALLOW_HEADERS]
        .to_str()
        .unwrap()
        .to_lowercase();
    assert!(
        allowed_headers
            .split(',')
            .any(|name| name.trim() == "authorization")
    );
    assert_eq!(
        own.headers()[header::ACCESS_CONTROL_ALLOW_ORIGIN],
        "http://localhost:8080"
    );

    let foreign = app
        .oneshot(preflight("https://evil.example"))
        .await
        .unwrap();
    assert!(
        !foreign
            .headers()
            .contains_key(header::ACCESS_CONTROL_ALLOW_ORIGIN)
    );
}

#[tokio::test]
async fn health_answers_without_a_session() {
    let (pool, _) = common::setup().await;
    let app = seldon::webserver::router(&common::di(pool));

    let (status, _) = send(&app, get("/health", None)).await;

    assert_eq!(status, StatusCode::OK);
}

#[tokio::test]
async fn released_apps_still_reach_the_api_without_its_prefix() {
    let (app, _) = app().await;
    let (_, session) = register(&app).await;

    let (status, me) = send(&app, get("/auth/me", Some(&session))).await;

    assert_eq!(status, StatusCode::OK);
    assert_eq!(me, send(&app, get("/api/auth/me", Some(&session))).await.1);
}

#[tokio::test]
async fn legal_pages_of_the_operator_are_public() {
    let (pool, _) = common::setup().await;
    let mut config = common::test_config();
    config.legal.imprint_urls.insert(
        "de".to_string(),
        "https://example.test/impressum".to_string(),
    );
    let app = seldon::webserver::router(&common::di_with(pool, config, common::mailer()));

    let (status, body) = send(&app, get("/api/legal", None)).await;

    assert_eq!(status, StatusCode::OK);
    assert_eq!(
        serde_json::from_slice::<Value>(&body).unwrap(),
        json!({"imprint_urls": {"de": "https://example.test/impressum"}, "privacy_urls": {}})
    );
}

#[tokio::test]
async fn the_email_is_changed_with_a_proof_and_the_emailed_code() {
    let (app, _) = app().await;
    let (_, session, recovery_codes) = register_with_recovery_codes(&app).await;
    let new_email = common::new_email("http-moved");

    let (status, started) = post_authenticated(
        &app,
        "/api/auth/me/email",
        &session,
        json!({
            "proof": {"password": common::PASSWORD, "code": recovery_codes[0]},
            "email": new_email,
        }),
    )
    .await;
    assert_eq!(status, StatusCode::ACCEPTED);
    let code = common::mailer().last_code_for(&new_email).unwrap();
    let (status, _) = post_authenticated(
        &app,
        "/api/auth/me/email/confirm",
        &session,
        json!({"change_id": started["change_id"], "code": code}),
    )
    .await;
    assert_eq!(status, StatusCode::NO_CONTENT);

    let (status, me) = send(&app, get("/api/auth/me", Some(&session))).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(
        serde_json::from_slice::<Value>(&me).unwrap()["email"],
        json!(new_email)
    );
}

#[tokio::test]
async fn an_account_is_deleted_only_with_a_proof() {
    let (app, _) = app().await;
    let (_, session, recovery_codes) = register_with_recovery_codes(&app).await;

    let (status, body) = post_authenticated(&app, "/api/auth/me/delete", &session, json!({})).await;
    assert_eq!(status, StatusCode::FORBIDDEN);
    assert_eq!(body, json!({"error": "not_allowed"}));

    let (status, _) = post_authenticated(
        &app,
        "/api/auth/me/delete",
        &session,
        json!({"proof": {"password": common::PASSWORD, "code": recovery_codes[0]}}),
    )
    .await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    assert_eq!(
        send(&app, get("/api/auth/me", Some(&session))).await.0,
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn a_guest_deletes_itself_without_a_proof() {
    let (app, _) = app().await;
    let (status, guest) = post_json(&app, "/api/auth/guest", json!({"device_name": "phone"})).await;
    assert_eq!(status, StatusCode::CREATED);
    let session = guest["token"].as_str().unwrap();

    let (status, _) =
        post_authenticated(&app, "/api/auth/me/delete", session, json!({"proof": null})).await;

    assert_eq!(status, StatusCode::NO_CONTENT);
    assert_eq!(
        send(&app, get("/api/auth/me", Some(session))).await.0,
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn an_oversized_push_is_refused_as_a_whole() {
    let (app, _) = app().await;
    let (_, session) = register(&app).await;
    let commands = (0..501)
        .map(|_| {
            envelope(
                &Uuid::new_v4().to_string(),
                command_envelope::Command::CreateBasket(CreateBasket {
                    basket_id: Uuid::new_v4().to_string(),
                    name: "Spam".to_string(),
                }),
            )
        })
        .collect();

    let (status, _) = send(
        &app,
        protobuf("/api/sync", &session, PushCommandsRequest { commands }),
    )
    .await;

    assert_eq!(status, StatusCode::PAYLOAD_TOO_LARGE);
}

#[tokio::test]
async fn every_response_carries_a_reference_and_errors_only_a_code() {
    let (app, _) = app().await;

    let response = app
        .clone()
        .oneshot(get("/api/auth/me", Some("unknown")))
        .await
        .unwrap();
    let reference = response.headers()["x-trace-id"]
        .to_str()
        .unwrap()
        .to_string();
    let status = response.status();
    let body = to_bytes(response.into_body(), usize::MAX).await.unwrap();

    assert_eq!(status, StatusCode::UNAUTHORIZED);
    assert_eq!(reference.len(), 32);
    assert_eq!(
        serde_json::from_slice::<Value>(&body).unwrap(),
        json!({"error": "unauthorized"})
    );
    let ok = app.oneshot(get("/api/legal", None)).await.unwrap();
    assert!(ok.headers().contains_key("x-trace-id"));
}

fn operator(name: &str) -> seldon::config::LegalOperator {
    seldon::config::LegalOperator {
        name: name.to_string(),
        address: vec![
            "Musterstraße 1".to_string(),
            "12345 Musterstadt".to_string(),
        ],
        email: "operator@example.test".to_string(),
        phone: Some("+49 000 000".to_string()),
        contact_form: None,
        hosting_provider: None,
        email_provider: None,
        observability_provider: None,
        reverse_proxy_logs: false,
        log_retention_days: 14,
        supervisory_authority: "the authority".to_string(),
        last_updated: "2026-10-01".to_string(),
        record: seldon::config::LegalRecordDetails::default(),
    }
}

async fn app_with_operator(operator: seldon::config::LegalOperator) -> Router {
    let (pool, _) = common::setup().await;
    let mut config = common::test_config();
    config.legal.operator = Some(operator);
    seldon::webserver::router(&common::di_with(pool, config, common::mailer()))
}

#[tokio::test]
async fn the_operators_pages_are_served_and_linked() {
    let app = app_with_operator(operator("Erika <b>Mustermann</b>")).await;

    let (_, links) = send(&app, get("/api/legal", None)).await;
    assert_eq!(
        serde_json::from_slice::<Value>(&links).unwrap(),
        json!({
            "imprint_urls": {"de": "/legal/imprint"},
            "privacy_urls": {"de": "/legal/privacy?lang=de", "en": "/legal/privacy?lang=en"},
        })
    );

    let (status, imprint) = send(&app, get("/api/legal/imprint", None)).await;
    let imprint = String::from_utf8(imprint).unwrap();
    assert_eq!(status, StatusCode::OK);
    assert!(imprint.contains("Erika &lt;b&gt;Mustermann&lt;/b&gt;"));
    assert!(imprint.contains("12345 Musterstadt"));

    let markdown = app
        .clone()
        .oneshot(
            Request::builder()
                .uri("/api/legal/imprint")
                .header(header::ACCEPT, "text/markdown")
                .body(Body::empty())
                .unwrap(),
        )
        .await
        .unwrap();
    assert!(
        markdown.headers()[header::CONTENT_TYPE]
            .to_str()
            .unwrap()
            .starts_with("text/markdown")
    );
    let markdown = to_bytes(markdown.into_body(), usize::MAX).await.unwrap();
    assert!(
        String::from_utf8(markdown.to_vec())
            .unwrap()
            .contains("Erika \\<b\\>Mustermann")
    );

    let (_, english) = send(&app, get("/api/legal/privacy?lang=fr", None)).await;
    assert!(
        String::from_utf8(english)
            .unwrap()
            .contains("Privacy policy")
    );
    let (_, german) = send(&app, get("/api/legal/privacy?lang=de", None)).await;
    assert!(
        String::from_utf8(german)
            .unwrap()
            .contains("Datenschutzerklärung")
    );
}

#[tokio::test]
async fn without_an_operator_there_are_no_pages() {
    let (app, _) = app().await;

    assert_eq!(
        send(&app, get("/api/legal/imprint", None)).await.0,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        send(&app, get("/api/legal/privacy", None)).await.0,
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn an_operator_copied_from_the_example_is_refused() {
    let (pool, _) = common::setup().await;
    let mut config = common::test_config();
    config.legal.operator = Some(operator("CHANGE_ME"));

    let started = seldon::di::DIContainer::with_parts(config, pool, common::mailer(), Vec::new());

    assert!(started.is_err());
}

fn from_app(uri: &str, session: &str, client: &str) -> Request<Body> {
    Request::builder()
        .uri(uri)
        .header("authorization", format!("Bearer {session}"))
        .header("x-seldon-client", client)
        .body(Body::empty())
        .unwrap()
}

async fn guest(app: &Router) -> String {
    let (status, guest) = post_json(app, "/api/auth/guest", json!({"device_name": "phone"})).await;
    assert_eq!(status, StatusCode::CREATED);
    guest["token"].as_str().unwrap().to_owned()
}

async fn app_with_clients(clients: seldon::config::Clients) -> (Router, sqlx::PgPool) {
    let (pool, _) = common::setup().await;
    let mut config = common::test_config();
    config.clients = clients;
    (
        seldon::webserver::router(&common::di_with(pool.clone(), config, common::mailer())),
        pool,
    )
}

#[tokio::test]
async fn the_session_remembers_the_app_it_was_last_used_from() {
    let (app, pool) = app().await;
    let session = guest(&app).await;

    let (status, _) = send(&app, from_app("/api/auth/me", &session, "android/1.1.0+3")).await;
    assert_eq!(status, StatusCode::OK);
    let (status, _) = send(&app, get("/api/auth/me", Some(&session))).await;
    assert_eq!(status, StatusCode::OK);

    let (platform, version): (String, String) = sqlx::query_as(
        "SELECT client_platform::TEXT, app_version FROM sessions \
         WHERE token_hash = sha256(convert_to($1, 'UTF8'))",
    )
    .bind(&session)
    .fetch_one(&pool)
    .await
    .unwrap();
    assert_eq!(
        (platform.as_str(), version.as_str()),
        ("android", "1.1.0+3")
    );
}

#[tokio::test]
async fn older_apps_get_a_hint_and_apps_below_the_minimum_are_refused() {
    let (app, _) = app_with_clients(seldon::config::Clients {
        min_app_version: Some("1.1.0+3".to_owned()),
        recommended_app_version: Some("1.2.0+4".to_owned()),
        update_url: Some("https://example.org/releases/{version}".to_owned()),
    })
    .await;
    let session = guest(&app).await;
    let header = |response: &axum::response::Response, name: &str| {
        response
            .headers()
            .get(name)
            .map(|value| value.to_str().unwrap().to_owned())
    };
    let update = |response: &axum::response::Response| header(response, "x-seldon-update");
    let update_url = |response: &axum::response::Response| header(response, "x-seldon-update-url");

    let current = app
        .clone()
        .oneshot(from_app("/api/auth/me", &session, "android/1.2.0+4"))
        .await
        .unwrap();
    assert_eq!(current.status(), StatusCode::OK);
    assert_eq!(update(&current), None);
    assert_eq!(update_url(&current), None);

    let older = app
        .clone()
        .oneshot(from_app("/api/auth/me", &session, "android/1.1.0+3"))
        .await
        .unwrap();
    assert_eq!(older.status(), StatusCode::OK);
    assert_eq!(update(&older).as_deref(), Some("recommended"));
    assert_eq!(
        update_url(&older).as_deref(),
        Some("https://example.org/releases/1.2.0")
    );

    let outdated = app
        .clone()
        .oneshot(from_app(
            "/api/items/search?q=milk",
            &session,
            "android/1.0.0+2",
        ))
        .await
        .unwrap();
    assert_eq!(outdated.status(), StatusCode::UPGRADE_REQUIRED);
    assert_eq!(update(&outdated).as_deref(), Some("required"));
    assert_eq!(
        update_url(&outdated).as_deref(),
        Some("https://example.org/releases/1.2.0")
    );
    let body = to_bytes(outdated.into_body(), usize::MAX).await.unwrap();
    assert_eq!(
        serde_json::from_slice::<Value>(&body).unwrap()["error"],
        "app_outdated"
    );

    let account = app
        .clone()
        .oneshot(from_app("/api/auth/me", &session, "android/1.0.0+2"))
        .await
        .unwrap();
    assert_eq!(
        account.status(),
        StatusCode::OK,
        "an outdated app can still sign out and delete its account"
    );
    assert_eq!(update(&account).as_deref(), Some("required"));

    let unlabelled = send(&app, get("/api/auth/me", Some(&session))).await.0;
    assert_eq!(unlabelled, StatusCode::OK, "apps predating the header");
    let legal = app
        .oneshot(from_app("/api/legal", &session, "android/1.0.0+2"))
        .await
        .unwrap();
    assert_ne!(legal.status(), StatusCode::UPGRADE_REQUIRED);
}
