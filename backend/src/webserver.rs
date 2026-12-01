use std::{net::SocketAddr, sync::Arc, time::Duration};

use axum::http::{
    HeaderName, HeaderValue, Method, StatusCode,
    header::{ACCEPT_LANGUAGE, AUTHORIZATION, CONTENT_TYPE},
};
use axum::{
    Router,
    extract::DefaultBodyLimit,
    middleware,
    routing::{delete, get, post, put},
};
use tower_http::cors::{AllowOrigin, CorsLayer};

use opentelemetry::KeyValue;

use crate::{
    api,
    api::middleware::rate_limit::RateLimiter,
    di::DIContainer,
    domain::{self, telemetry::MAINTENANCE_RUNS},
};

const MAINTENANCE_INTERVAL: Duration = Duration::from_hours(1);
const HEALTHCHECK_TIMEOUT: Duration = Duration::from_secs(5);

pub async fn start_webserver(di_container: DIContainer) -> Result<(), Box<dyn std::error::Error>> {
    let addr = SocketAddr::from(([0, 0, 0, 0], di_container.config.application.port));
    tracing::info!("Server running on http://{}", addr);

    let listener = tokio::net::TcpListener::bind(addr).await?;
    let rate_limiter = RateLimiter::per_minute(di_container.config.auth.requests_per_minute);
    spawn_maintenance(di_container.auth_handler.clone(), rate_limiter.clone());

    let server = axum::serve(
        listener,
        router_with(&di_container, rate_limiter)
            .into_make_service_with_connect_info::<SocketAddr>(),
    );
    // Returns instead of draining connections: open WebSockets would never finish, and
    // clients reconnect and resync anyway.
    tokio::select! {
        result = server => result?,
        () = stop_requested() => tracing::info!("Shutting down"),
    }
    Ok(())
}

async fn stop_requested() {
    let interrupt = tokio::signal::ctrl_c();
    #[cfg(unix)]
    {
        let mut terminate =
            tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())
                .expect("installing the SIGTERM handler never fails");
        tokio::select! {
            _ = interrupt => {}
            _ = terminate.recv() => {}
        }
    }
    #[cfg(not(unix))]
    let _ = interrupt.await;
}

fn spawn_maintenance(auth: Arc<domain::auth::Handler>, rate_limiter: Arc<RateLimiter>) {
    tokio::spawn(async move {
        let mut interval = tokio::time::interval(MAINTENANCE_INTERVAL);
        loop {
            interval.tick().await;
            rate_limiter.forget_idle_clients();
            let outcome = match auth.run_maintenance().await {
                Ok(()) => "ok",
                Err(error) => {
                    tracing::error!("Auth maintenance failed: {error}");
                    "failed"
                }
            };
            MAINTENANCE_RUNS.add(1, &[KeyValue::new("outcome", outcome)]);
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
        .route(
            "/register/email",
            post(api::auth::confirm_registration_email),
        )
        .route(
            "/register/authenticator",
            post(api::auth::start_registration_authenticator),
        )
        .route(
            "/register/passkey/start",
            post(api::auth::start_registration_passkey),
        )
        .route(
            "/register/passkey/finish",
            post(api::auth::finish_registration_passkey),
        )
        .route("/register/confirm", post(api::auth::confirm_registration))
        .route("/login", post(api::auth::login))
        .route("/login/confirm", post(api::auth::confirm_login))
        .route("/password-reset", post(api::auth::start_password_reset))
        .route(
            "/password-reset/confirm",
            post(api::auth::complete_password_reset),
        )
        .route("/oidc/session", post(api::auth::oidc_session))
        .route("/passkey/login/start", post(api::auth::start_passkey_login))
        .route(
            "/passkey/login/finish",
            post(api::auth::finish_passkey_login),
        )
        .route(
            "/login/passkey/start",
            post(api::auth::start_passkey_second_factor),
        )
        .route(
            "/login/passkey/finish",
            post(api::auth::finish_passkey_second_factor),
        )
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
        .route("/me/security", get(api::auth::account_security))
        .route(
            "/me/reauthenticate",
            post(api::auth::start_reauthentication),
        )
        .route("/me/email", post(api::auth::start_email_change))
        .route("/me/email/confirm", post(api::auth::confirm_email_change))
        .route("/me/delete", post(api::auth::delete_account))
        .route("/me/password", post(api::auth::set_password))
        .route("/me/password/remove", post(api::auth::remove_password))
        .route(
            "/me/authenticator",
            post(api::auth::start_authenticator_setup),
        )
        .route(
            "/me/authenticator/confirm",
            post(api::auth::confirm_authenticator_setup),
        )
        .route(
            "/me/authenticator/remove",
            post(api::auth::remove_authenticator),
        )
        .route(
            "/me/passkeys/start",
            post(api::auth::start_passkey_registration),
        )
        .route(
            "/me/passkeys/finish",
            post(api::auth::finish_passkey_registration),
        )
        .route("/me/passkeys/{id}/remove", post(api::auth::delete_passkey))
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
        .route("/state", get(api::command_sync::state))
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
        .route("/stats", get(api::item::stats))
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
        .route("/sharing/contacts", get(api::sharing::contacts))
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

    let cors = cors(&di_container.config.application.web_origins);

    let well_known_router = Router::new()
        .route("/assetlinks.json", get(api::auth::assetlinks))
        .with_state(Arc::new(
            di_container.config.auth.passkeys.android_apps.clone(),
        ));

    let legal_router = Router::new()
        .route("/legal", get(api::legal::legal))
        .route("/legal/imprint", get(api::legal::imprint))
        .route("/legal/privacy", get(api::legal::privacy))
        .with_state(api::legal::LegalState::new(&di_container.config));

    // Outdated apps still sign in and out and delete their account; only the lists are refused.
    let lists_router = Router::new()
        .nest("/sync", sync_router.merge(sync_events_router))
        .nest("/items", items_router)
        .nest("/debug", debug_router)
        .merge(sharing_router)
        .layer(middleware::from_fn(
            crate::api::middleware::client::require_supported_app,
        ));

    let api_router = Router::new()
        .nest("/auth", public_auth_router.merge(me_router))
        .merge(lists_router)
        .merge(legal_router);

    // Released apps call the API without the prefix; it stays until they are gone.
    Router::new()
        .nest("/api", api_router.clone())
        .merge(api_router)
        .nest("/.well-known", well_known_router)
        .layer(DefaultBodyLimit::max(api::MAX_REQUEST_BYTES))
        .layer(middleware::from_fn_with_state(
            di_container.update_policy.clone(),
            crate::api::middleware::client::identify_client,
        ))
        .layer(middleware::from_fn(
            crate::api::middleware::telemetry::trace_request,
        ))
        .layer(cors)
        .route("/health", get(health))
}

async fn health() -> StatusCode {
    StatusCode::OK
}

pub async fn healthcheck(port: u16) -> Result<(), Box<dyn std::error::Error>> {
    crate::infrastructure::tls::install_crypto_provider();
    reqwest::Client::builder()
        .timeout(HEALTHCHECK_TIMEOUT)
        .build()?
        .get(format!("http://127.0.0.1:{port}/health"))
        .send()
        .await?
        .error_for_status()?;
    Ok(())
}

fn cors(web_origins: &[String]) -> CorsLayer {
    let origins: Vec<HeaderValue> = web_origins
        .iter()
        .filter_map(|origin| match origin.parse() {
            Ok(origin) => Some(origin),
            Err(_) => {
                tracing::error!(origin, "Ignoring invalid web origin");
                None
            }
        })
        .collect();
    CorsLayer::new()
        .allow_origin(AllowOrigin::list(origins))
        .allow_methods([Method::GET, Method::POST, Method::PUT, Method::DELETE])
        .allow_headers([
            AUTHORIZATION,
            CONTENT_TYPE,
            ACCEPT_LANGUAGE,
            crate::api::middleware::client::CLIENT_HEADER,
        ])
        .expose_headers([
            HeaderName::from_static(crate::api::middleware::telemetry::TRACE_ID_HEADER),
            crate::api::middleware::client::UPDATE_HEADER,
            crate::api::middleware::client::UPDATE_URL_HEADER,
        ])
}
