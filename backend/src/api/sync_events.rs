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
use serde::{Deserialize, Serialize};
use tokio::time::{Instant, interval_at, timeout};
use uuid::Uuid;

use crate::domain::{auth, command, notification::UserEvent};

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
    Auth { session_id: String },
}

#[derive(Debug, Serialize)]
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
    upgrade.on_upgrade(move |socket| run(socket, state))
}

async fn run(mut socket: WebSocket, state: SyncEventsState) {
    let Some(user_id) = authenticate(&mut socket, &state.auth).await else {
        tracing::debug!("Sync events: authentication failed, closing");
        let _ = socket.send(Message::Close(None)).await;
        return;
    };
    tracing::debug!(%user_id, "Sync events: connected");

    // Subscribed before `ready`: the client pulls on `ready`, so nothing committed
    // after that pull can slip through.
    let mut subscription = state.commands.subscribe_changes(user_id);
    if send(&mut socket, ServerMessage::Ready).await.is_err() {
        return;
    }

    let mut heartbeat = interval_at(Instant::now() + HEARTBEAT_INTERVAL, HEARTBEAT_INTERVAL);
    loop {
        let sent = tokio::select! {
            event = subscription.next() => match event {
                None => break,
                Some(UserEvent::DataChanged) => send(&mut socket, ServerMessage::Changed).await,
                Some(UserEvent::ProfileChanged) => {
                    send(&mut socket, ServerMessage::ProfileChanged).await
                }
                Some(UserEvent::Missed) => {
                    match send(&mut socket, ServerMessage::Changed).await {
                        Ok(()) => send(&mut socket, ServerMessage::ProfileChanged).await,
                        failed => failed,
                    }
                }
            },
            _ = heartbeat.tick() => send(&mut socket, ServerMessage::Heartbeat).await,
            incoming = socket.recv() => match incoming {
                None | Some(Err(_)) | Some(Ok(Message::Close(_))) => break,
                Some(Ok(_)) => Ok(()),
            },
        };
        if sent.is_err() {
            break;
        }
    }
    tracing::debug!(%user_id, "Sync events: disconnected");
}

async fn authenticate(socket: &mut WebSocket, auth: &auth::Handler) -> Option<Uuid> {
    let message = timeout(AUTH_TIMEOUT, socket.recv()).await.ok()??.ok()?;
    let Message::Text(text) = message else {
        return None;
    };
    let ClientMessage::Auth { session_id } = serde_json::from_str(text.as_str()).ok()?;
    let user = auth.verify_session(&session_id).await.ok()??;
    Some(user.user_id)
}

async fn send(socket: &mut WebSocket, message: ServerMessage) -> Result<(), axum::Error> {
    let json = serde_json::to_string(&message).expect("server messages always serialize");
    socket.send(Message::Text(json.into())).await
}
