use std::net::SocketAddr;

use axum::{
    Router, middleware,
    routing::{delete, get, post},
};
use tower_http::cors::{Any, CorsLayer};
use tower_http::trace::{DefaultMakeSpan, DefaultOnRequest, DefaultOnResponse, TraceLayer};
use tracing::Level;

use crate::{api, di::DIContainer};

pub async fn start_webserver(di_container: DIContainer) -> Result<(), Box<dyn std::error::Error>> {
    let auth_router = Router::new()
        .route("/register", post(api::auth::register))
        .route("/login", post(api::auth::login))
        .route("/logout", post(api::auth::logout))
        .route_layer(middleware::from_fn(crate::api::middleware::logging::log_body))
        .with_state(di_container.auth_handler.clone());

    let me_router = Router::new()
        .route("/me", get(api::auth::me))
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::api::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.auth_handler.clone());

    let sync_router = Router::new()
        .route("/", post(api::command_sync::push))
        .route("/changes", post(api::command_sync::pull))
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::api::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.command_sync_handler.clone());

    // Authenticates via its first message instead of the session header,
    // which browsers can't set on a WebSocket handshake.
    let sync_events_router = Router::new()
        .route("/events", get(api::sync_events::events))
        .with_state(api::sync_events::SyncEventsState {
            auth: di_container.auth_handler.clone(),
            commands: di_container.command_sync_handler.clone(),
        });

    let items_router = Router::new()
        .route("/search", get(api::item::search))
        .route("/{id}", delete(api::item::delete))
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::api::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.item_handler);

    // Layers run outermost-last-added: auth_middleware populates AuthState
    // before require_debug reads it.
    let debug_router = Router::new()
        .route("/shops/{id}/graph", get(api::debug::shop_graph))
        .route("/baskets/{id}/consumptions", get(api::debug::basket_consumptions))
        .route_layer(middleware::from_fn(crate::api::middleware::auth::require_debug))
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::api::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.debug_handler);

    let sharing_router = Router::new()
        .route(
            "/baskets/{id}/members",
            get(api::sharing::list_basket_members).post(api::sharing::add_basket_member),
        )
        .route(
            "/baskets/{id}/members/{user_id}",
            delete(api::sharing::remove_basket_member),
        )
        .route(
            "/shops/{id}/members",
            get(api::sharing::list_shop_members).post(api::sharing::add_shop_member),
        )
        .route(
            "/shops/{id}/members/{user_id}",
            delete(api::sharing::remove_shop_member),
        )
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::api::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.sharing_handler);

    let cors = CorsLayer::new()
        .allow_origin(Any)
        .allow_methods(Any)
        .allow_headers(Any);

    let router = Router::new()
        .nest("/auth", auth_router.merge(me_router))
        .nest("/sync", sync_router.merge(sync_events_router))
        .nest("/items", items_router)
        .nest("/debug", debug_router)
        .merge(sharing_router)
        .layer(
            // Log every request and response at debug, not just failures
            // (failures still log at error via the default on_failure hook).
            TraceLayer::new_for_http()
                .make_span_with(DefaultMakeSpan::new().level(Level::DEBUG))
                .on_request(DefaultOnRequest::new().level(Level::DEBUG))
                .on_response(DefaultOnResponse::new().level(Level::DEBUG)),
        )
        .layer(cors);

    let addr = SocketAddr::from(([0, 0, 0, 0], di_container.config.application.port));
    tracing::info!("Server running on http://{}", addr);

    let listener = tokio::net::TcpListener::bind(addr).await?;

    axum::serve(listener, router).await?;
    Ok(())
}
