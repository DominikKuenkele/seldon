//! Auth comes as the first message because browsers can't set headers on a
//! WebSocket handshake.

use std::{sync::Arc, time::Duration};

use axum::{
    extract::{
        State,
        ws::{Message, WebSocket, WebSocketUpgrade},
    },
    response::IntoResponse,
};
use opentelemetry::KeyValue;
use serde::{Deserialize, Serialize};
use tokio::time::{Instant, interval_at, timeout};
use tracing::Instrument;
use uuid::Uuid;

use crate::{
    domain::{
        auth, command,
        telemetry::{LIVE_CLOSED, LIVE_CONNECTIONS, LIVE_MISSED},
    },
    entities::notification::UserEvent,
};

const AUTH_TIMEOUT: Duration = Duration::from_secs(10);
/// Below the common 60s idle timeout of reverse proxies.
const HEARTBEAT_INTERVAL: Duration = Duration::from_secs(50);

#[derive(Clone)]
pub struct SyncEventsState {
    pub auth: Arc<auth::Handler>,
    pub commands: Arc<command::Handler>,
}

#[derive(Debug, Deserialize)]
#[serde(tag = "type", rename_all = "snake_case")]
enum ClientMessage {
    Auth { token: String },
}

#[derive(Debug, Clone, Copy, Serialize)]
#[serde(tag = "type", rename_all = "snake_case")]
enum ServerMessage {
    Ready,
    Changed,
    ProfileChanged,
    Heartbeat,
}

pub async fn events(
    State(state): State<SyncEventsState>,
    upgrade: WebSocketUpgrade,
) -> impl IntoResponse {
    upgrade
        .max_message_size(16 * 1024)
        .on_upgrade(move |socket| run(socket, state))
}

async fn run(socket: WebSocket, state: SyncEventsState) {
    // Its own trace for the whole connection, which can last hours.
    let span = tracing::info_span!(
        parent: None,
        "sync_events.connection",
        user_id = tracing::field::Empty,
        messages_sent = tracing::field::Empty,
        closed_by = tracing::field::Empty,
    );
    let (messages_sent, closed_by) = serve(socket, state).instrument(span.clone()).await;
    span.record("messages_sent", messages_sent);
    span.record("closed_by", closed_by);
    LIVE_CLOSED.add(1, &[KeyValue::new("reason", closed_by)]);
}

async fn serve(mut socket: WebSocket, state: SyncEventsState) -> (u32, &'static str) {
    let Some((user_id, token)) = authenticate(&mut socket, &state.auth).await else {
        let _ = socket.send(Message::Close(None)).await;
        return (0, "auth_failed");
    };
    tracing::Span::current().record("user_id", tracing::field::display(user_id));
    LIVE_CONNECTIONS.add(1, &[]);
    let result = serve_authenticated(&mut socket, &state, user_id, &token).await;
    LIVE_CONNECTIONS.add(-1, &[]);
    let _ = socket.send(Message::Close(None)).await;
    result
}

async fn serve_authenticated(
    socket: &mut WebSocket,
    state: &SyncEventsState,
    user_id: Uuid,
    token: &str,
) -> (u32, &'static str) {
    // Subscribed before `ready`: the client pulls on `ready`, so nothing committed
    // after that pull can slip through.
    let mut subscription = state.commands.subscribe_changes(user_id);
    let mut messages_sent = 0;
    if send(socket, ServerMessage::Ready).await.is_err() {
        return (messages_sent, "send_failed");
    }
    messages_sent += 1;

    let mut heartbeat = interval_at(Instant::now() + HEARTBEAT_INTERVAL, HEARTBEAT_INTERVAL);
    let closed_by = loop {
        let messages: &[ServerMessage] = tokio::select! {
            event = subscription.next() => match event {
                None => break "server",
                Some(UserEvent::DataChanged) => &[ServerMessage::Changed],
                Some(UserEvent::ProfileChanged) => &[ServerMessage::ProfileChanged],
                Some(UserEvent::SessionsChanged) => {
                    if !still_valid(&state.auth, token).await {
                        break "session_ended";
                    }
                    &[]
                }
                Some(UserEvent::Missed) => {
                    LIVE_MISSED.add(1, &[]);
                    if !still_valid(&state.auth, token).await {
                        break "session_ended";
                    }
                    &[ServerMessage::Changed, ServerMessage::ProfileChanged]
                }
            },
            _ = heartbeat.tick() => {
                if !still_valid(&state.auth, token).await {
                    break "session_ended";
                }
                &[ServerMessage::Heartbeat]
            }
            incoming = socket.recv() => match incoming {
                None | Some(Err(_) | Ok(Message::Close(_))) => break "client",
                Some(Ok(_)) => &[],
            },
        };
        let mut failed = false;
        for message in messages {
            if send(socket, *message).await.is_err() {
                failed = true;
                break;
            }
            messages_sent += 1;
        }
        if failed {
            break "send_failed";
        }
    };
    (messages_sent, closed_by)
}

async fn authenticate(socket: &mut WebSocket, auth: &auth::Handler) -> Option<(Uuid, String)> {
    let message = timeout(AUTH_TIMEOUT, socket.recv()).await.ok()??.ok()?;
    let Message::Text(text) = message else {
        return None;
    };
    let ClientMessage::Auth { token } = serde_json::from_str(text.as_str()).ok()?;
    let user = auth.verify_session(&token).await.ok()??;
    Some((user.user_id, token))
}

/// Logout, revocation or idleness end the session; its live updates end with it.
async fn still_valid(auth: &auth::Handler, token: &str) -> bool {
    // Outside the connection's trace, which would otherwise collect a check
    // every heartbeat.
    let check = auth.verify_session(token).instrument(tracing::Span::none());
    matches!(check.await, Ok(Some(_)))
}

async fn send(socket: &mut WebSocket, message: ServerMessage) -> Result<(), axum::Error> {
    let json = serde_json::to_string(&message).expect("server messages always serialize");
    socket.send(Message::Text(json.into())).await
}
