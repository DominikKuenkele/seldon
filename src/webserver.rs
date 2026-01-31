use std::net::SocketAddr;

use axum::{
    Router,
    routing::{get, post},
};

use crate::{api, di::DIContainer};

pub async fn start_webserver(di_container: DIContainer) -> Result<(), Box<dyn std::error::Error>> {
    let router = Router::new()
        .route("/items/{id}", get(api::item::get_item))
        .route("/items", post(api::item::create_item))
        .with_state(di_container.item_handler);

    let addr = SocketAddr::from(([127, 0, 0, 1], di_container.config.application.port));
    tracing::info!("Server running on http://{}", addr);

    let listener = tokio::net::TcpListener::bind(addr).await?;

    axum::serve(listener, router).await?;
    Ok(())
}
