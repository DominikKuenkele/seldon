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
        .route_layer(middleware::from_fn(crate::middleware::logging::log_body))
        .with_state(di_container.auth_handler.clone());

    let sync_router = Router::new()
        .route("/", post(api::command_sync::push))
        .route("/changes", post(api::command_sync::pull))
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.command_sync_handler);

    let items_router = Router::new()
        .route("/search", get(api::item::search))
        .route("/{id}", delete(api::item::delete))
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.item_handler);

    let cors = CorsLayer::new()
        .allow_origin(Any)
        .allow_methods(Any)
        .allow_headers(Any);

    let router = Router::new()
        .nest("/auth", auth_router)
        .nest("/sync", sync_router)
        .nest("/items", items_router)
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
