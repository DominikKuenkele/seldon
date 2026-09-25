mod common;

use std::{net::SocketAddr, time::Duration};

use futures_util::{SinkExt, StreamExt};
use serde_json::{Value, json};
use shopping::{di::DIContainer, entities::membership::SharedEntity};
use tokio::net::TcpStream;
use tokio_tungstenite::{MaybeTlsStream, WebSocketStream, connect_async, tungstenite::Message};
use uuid::Uuid;

type Socket = WebSocketStream<MaybeTlsStream<TcpStream>>;

const QUIET: Duration = Duration::from_millis(500);

async fn serve(di: &DIContainer) -> SocketAddr {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let address = listener.local_addr().unwrap();
    let router = shopping::webserver::router(di);
    tokio::spawn(async move { axum::serve(listener, router).await.unwrap() });
    address
}

struct Account {
    id: Uuid,
    email: String,
    session: String,
}

async fn account(di: &DIContainer) -> Account {
    let email = format!("{}@ws.test", Uuid::new_v4());
    let session = di.auth_handler.register(&email, "secret1").await.unwrap();
    let id = di
        .auth_handler
        .verify_session(&session)
        .await
        .unwrap()
        .unwrap()
        .user_id;
    Account { id, email, session }
}

async fn open(address: SocketAddr, session: &str) -> Socket {
    let (mut socket, _) = connect_async(format!("ws://{address}/sync/events"))
        .await
        .unwrap();
    socket
        .send(Message::text(
            json!({"type": "auth", "session_id": session}).to_string(),
        ))
        .await
        .unwrap();
    socket
}

/// The next message's `type`; `None` if the socket stays quiet or closes.
async fn next_event(socket: &mut Socket) -> Option<String> {
    loop {
        match tokio::time::timeout(QUIET, socket.next()).await {
            Ok(Some(Ok(Message::Text(text)))) => {
                let event: Value = serde_json::from_str(&text).unwrap();
                return event["type"].as_str().map(str::to_string);
            }
            Ok(Some(Ok(Message::Ping(_) | Message::Pong(_)))) => continue,
            _ => return None,
        }
    }
}

async fn ready(address: SocketAddr, session: &str) -> Socket {
    let mut socket = open(address, session).await;
    assert_eq!(next_event(&mut socket).await.as_deref(), Some("ready"));
    socket
}

#[tokio::test]
async fn an_unknown_session_gets_no_events() {
    let (pool, _) = common::setup().await;
    let di = common::di(pool);
    let address = serve(&di).await;

    let mut socket = open(address, "not-a-session").await;

    assert_eq!(next_event(&mut socket).await, None);
}

#[tokio::test]
async fn changes_to_a_shared_basket_poke_every_member_and_nobody_else() {
    let (pool, _) = common::setup().await;
    let di = common::di(pool);
    let address = serve(&di).await;
    let (alice, bob, carol) = (account(&di).await, account(&di).await, account(&di).await);
    let commands = &*di.command_sync_handler;
    let basket = Uuid::new_v4();
    common::create_basket(commands, alice.id, basket).await;
    di.sharing_handler
        .add(alice.id, SharedEntity::Basket(basket), &bob.email)
        .await
        .unwrap();

    let mut alice_socket = ready(address, &alice.session).await;
    let mut bob_socket = ready(address, &bob.session).await;
    let mut carol_socket = ready(address, &carol.session).await;
    common::add_item(commands, bob.id, basket, Uuid::new_v4(), "Milk", 1).await;

    assert_eq!(
        next_event(&mut alice_socket).await.as_deref(),
        Some("changed")
    );
    assert_eq!(
        next_event(&mut bob_socket).await.as_deref(),
        Some("changed")
    );
    assert_eq!(next_event(&mut carol_socket).await, None);
}

#[tokio::test]
async fn a_language_change_reaches_only_that_users_devices() {
    let (pool, _) = common::setup().await;
    let di = common::di(pool);
    let address = serve(&di).await;
    let (alice, bob) = (account(&di).await, account(&di).await);
    let mut alice_phone = ready(address, &alice.session).await;
    let alice_desktop_session = di
        .auth_handler
        .login(&alice.email, "secret1")
        .await
        .unwrap();
    let mut alice_desktop = ready(address, &alice_desktop_session).await;
    let mut bob_socket = ready(address, &bob.session).await;

    di.auth_handler
        .set_language(alice.id, Some("de"))
        .await
        .unwrap();

    assert_eq!(
        next_event(&mut alice_phone).await.as_deref(),
        Some("profile_changed")
    );
    assert_eq!(
        next_event(&mut alice_desktop).await.as_deref(),
        Some("profile_changed")
    );
    assert_eq!(next_event(&mut bob_socket).await, None);
}
