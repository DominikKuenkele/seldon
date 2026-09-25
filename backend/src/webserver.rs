use std::{net::SocketAddr, sync::Arc, time::Duration};

use axum::{
    Router, middleware,
    routing::{delete, get, post, put},
};
use tower_http::cors::CorsLayer;
use tower_http::trace::{DefaultMakeSpan, DefaultOnRequest, DefaultOnResponse, TraceLayer};
use tracing::Level;

use crate::{api, api::middleware::rate_limit::RateLimiter, di::DIContainer, domain};

const MAINTENANCE_INTERVAL: Duration = Duration::from_secs(60 * 60);

pub async fn start_webserver(di_container: DIContainer) -> Result<(), Box<dyn std::error::Error>> {
    let addr = SocketAddr::from(([0, 0, 0, 0], di_container.config.application.port));
    tracing::info!("Server running on http://{}", addr);

    let listener = tokio::net::TcpListener::bind(addr).await?;
    let rate_limiter = RateLimiter::per_minute(di_container.config.auth.requests_per_minute);
    spawn_maintenance(di_container.auth_handler.clone(), rate_limiter.clone());

    axum::serve(
        listener,
        router_with(&di_container, rate_limiter)
            .into_make_service_with_connect_info::<SocketAddr>(),
    )
    .await?;
    Ok(())
}

fn spawn_maintenance(auth: Arc<domain::auth::Handler>, rate_limiter: Arc<RateLimiter>) {
    tokio::spawn(async move {
        let mut interval = tokio::time::interval(MAINTENANCE_INTERVAL);
        loop {
            interval.tick().await;
            rate_limiter.forget_idle_clients();
            if let Err(error) = auth.run_maintenance().await {
                tracing::error!("Auth maintenance failed: {error}");
            }
        }
    });
}

pub fn router(di_container: &DIContainer) -> Router {
    router_with(
        di_container,
        RateLimiter::per_minute(di_container.config.auth.requests_per_minute),
    )
}

fn router_with(di_container: &DIContainer, rate_limiter: Arc<RateLimiter>) -> Router {
    let public_auth_router = Router::new()
        .route("/guest", post(api::auth::start_guest))
        .route("/register", post(api::auth::register))
        .route("/register/confirm", post(api::auth::confirm_registration))
        .route("/login", post(api::auth::login))
        .route("/login/confirm", post(api::auth::confirm_login))
        .route("/oidc/session", post(api::auth::oidc_session))
        .route_layer(middleware::from_fn_with_state(
            rate_limiter.clone(),
            crate::api::middleware::rate_limit::rate_limit,
        ))
        .route("/oidc/providers", get(api::auth::oidc_providers))
        .route_layer(middleware::from_fn(
            crate::api::middleware::logging::log_body,
        ))
        .with_state(di_container.auth_handler.clone());

    let me_router = Router::new()
        .route("/logout", post(api::auth::logout))
        .route("/me", get(api::auth::me))
        .route("/me/language", put(api::auth::set_language))
        .route("/me/sessions", get(api::auth::sessions))
        .route("/me/sessions/{id}", delete(api::auth::revoke_session))
        .route("/me/password", post(api::auth::change_password))
        .route(
            "/me/authenticator",
            post(api::auth::start_authenticator_replacement),
        )
        .route(
            "/me/authenticator/confirm",
            post(api::auth::confirm_authenticator_replacement),
        )
        .route("/me/email/verify", post(api::auth::verify_email))
        .route(
            "/me/email/verification",
            post(api::auth::resend_email_verification).route_layer(middleware::from_fn_with_state(
                rate_limiter,
                crate::api::middleware::rate_limit::rate_limit,
            )),
        )
        .route_layer(middleware::from_fn(
            crate::api::middleware::logging::log_body,
        ))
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
        .with_state(di_container.item_handler.clone());

    // Layers run outermost-last-added: auth_middleware must set AuthState before
    // require_debug reads it.
    let debug_router = Router::new()
        .route("/shops/{id}/graph", get(api::debug::shop_graph))
        .route(
            "/baskets/{id}/consumptions",
            get(api::debug::basket_consumptions),
        )
        .route_layer(middleware::from_fn(
            crate::api::middleware::auth::require_debug,
        ))
        .route_layer(middleware::from_fn_with_state(
            di_container.auth_handler.clone(),
            crate::api::middleware::auth::auth_middleware,
        ))
        .with_state(di_container.debug_handler.clone());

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
        .with_state(di_container.sharing_handler.clone());

    // TODO: fix
    let cors = CorsLayer::very_permissive();

    Router::new()
        .nest("/auth", public_auth_router.merge(me_router))
        .nest("/sync", sync_router.merge(sync_events_router))
        .nest("/items", items_router)
        .nest("/debug", debug_router)
        .merge(sharing_router)
        .layer(
            TraceLayer::new_for_http()
                .make_span_with(DefaultMakeSpan::new().level(Level::DEBUG))
                .on_request(DefaultOnRequest::new().level(Level::DEBUG))
                .on_response(DefaultOnResponse::new().level(Level::DEBUG)),
        )
        .layer(cors)
}
