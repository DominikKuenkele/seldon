use std::net::SocketAddr;

use axum::{
    Router, middleware,
    routing::{delete, get, post},
};
use tower_http::cors::{Any, CorsLayer};
use tower_http::trace::TraceLayer;

use crate::{api, di::DIContainer};

pub async fn start_webserver(di_container: DIContainer) -> Result<(), Box<dyn std::error::Error>> {
    let item_router = Router::new()
        .route("/{id}", get(api::item::get_item))
        .route("/search", get(api::item::search_item))
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.item_handler);

    let basket_router = Router::new()
        .route("/", get(api::basket::list_baskets))
        .route("/", post(api::basket::add_basket))
        .route("/{id}", delete(api::basket::delete_basket))
        .route("/{id}", get(api::basket::get_basket))
        .route("/{id}/items", post(api::basket::add_item))
        .route("/{id}/items/{item_id}", delete(api::basket::remove_item))
        .route(
            "/{id}/items/{item_id}/consume",
            post(api::basket::consume_item),
        )
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.basket_handler);

    let shop_router = Router::new()
        .route("/", get(api::shop::list_shops))
        .route("/", post(api::shop::add_shop))
        .route("/{id}", delete(api::shop::delete_shop))
        .route("/{id}", get(api::shop::get_shop))
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.shop_handler);

    let auth_router = Router::new()
        .route("/register", post(api::auth::register))
        .route("/login", post(api::auth::login))
        .route("/logout", post(api::auth::logout))
        .with_state(di_container.auth_handler);

    let cors = CorsLayer::new()
        .allow_origin(Any)
        .allow_methods(Any)
        .allow_headers(Any);

    let router = Router::new()
        .nest("/items", item_router)
        .nest("/baskets", basket_router)
        .nest("/shops", shop_router)
        .nest("/auth", auth_router)
        .layer(TraceLayer::new_for_http())
        .layer(cors);

    let addr = SocketAddr::from(([0, 0, 0, 0], di_container.config.application.port));
    tracing::info!("Server running on http://{}", addr);

    let listener = tokio::net::TcpListener::bind(addr).await?;

    axum::serve(listener, router).await?;
    Ok(())
}
