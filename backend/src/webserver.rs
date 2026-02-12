use std::net::SocketAddr;

use axum::{
    Router,
    routing::{delete, get, post},
};

use crate::{api, di::DIContainer};

pub async fn start_webserver(di_container: DIContainer) -> Result<(), Box<dyn std::error::Error>> {
    let item_router = Router::new()
        .route("/{id}", get(api::item::get_item))
        .route("/", post(api::item::create_item))
        .route("/search", get(api::item::search_item))
        .with_state(di_container.item_handler);

    let basket_router = Router::new()
        .route("/{id}", get(api::basket::get_basket))
        .route("/{id}/items", post(api::basket::add_item))
        .route("/{id}/items/{item_id}", delete(api::basket::remove_item))
        .route(
            "/{id}/items/{item_id}/consume",
            post(api::basket::consume_item),
        )
        .with_state(di_container.basket_handler);

    let shop_router = Router::new()
        .route("/{id}", get(api::shop::get_shop))
        .with_state(di_container.shop_handler);

    let router = Router::new()
        .nest("/items", item_router)
        .nest("/baskets", basket_router)
        .nest("/shops", shop_router);

    let addr = SocketAddr::from(([127, 0, 0, 1], di_container.config.application.port));
    tracing::info!("Server running on http://{}", addr);

    let listener = tokio::net::TcpListener::bind(addr).await?;

    axum::serve(listener, router).await?;
    Ok(())
}
