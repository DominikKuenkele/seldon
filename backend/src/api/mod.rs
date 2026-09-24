//! Entrypoint layer: HTTP handlers and wire formats (JSON DTOs, protobuf),
//! translated to and from domain language.

pub mod auth;
pub mod command_sync;
pub mod debug;
pub mod item;
pub mod middleware;
pub mod protocol;
pub mod sharing;
pub mod sync_events;
