use std::sync::Arc;

use base64::{Engine, engine::general_purpose::STANDARD};
use sqlx::PgPool;
use webauthn_rs::{Webauthn, WebauthnBuilder, prelude::Url};

use crate::{
    config::{Config, Passkeys},
    domain::{
        self,
        auth::{Mailer, OidcProvider},
    },
    infrastructure::{
        mail::SmtpMailer,
        notification::InProcessChangeNotifier,
        oidc::HttpOidcProvider,
        postgres::{
            self, PgAuthRepository, PgCommandRepository, PgItemRepository,
            PgOrderingInsightsRepository,
        },
    },
};

pub struct DIContainer {
    pub config: Arc<Config>,
    pub update_policy: Arc<domain::client::UpdatePolicy>,
    pub auth_handler: Arc<domain::auth::Handler>,
    pub command_sync_handler: Arc<domain::command::Handler>,
    pub item_handler: Arc<domain::item::Handler>,
    pub debug_handler: Arc<domain::debug::Handler>,
    pub sharing_handler: Arc<domain::sharing::Handler>,
}

impl DIContainer {
    pub async fn build(config: Config) -> Result<Self, Box<dyn std::error::Error>> {
        let pool = postgres::connect(&config.postgres).await?;
        postgres::metrics::observe(&pool);
        Self::with_pool(config, pool)
    }

    pub fn with_pool(config: Config, pool: PgPool) -> Result<Self, Box<dyn std::error::Error>> {
        let mailer = SmtpMailer::new(&config.smtp, config.legal.operator.as_ref())
            .map_err(|error| error.0)?;
        let oidc_providers: Vec<Arc<dyn OidcProvider>> = config
            .auth
            .oidc_providers
            .iter()
            .map(|provider| Arc::new(HttpOidcProvider::new(provider.clone())) as _)
            .collect();
        Self::with_parts(config, pool, Arc::new(mailer), oidc_providers)
    }

    pub fn with_parts(
        config: Config,
        pool: PgPool,
        mailer: Arc<dyn Mailer>,
        oidc_providers: Vec<Arc<dyn OidcProvider>>,
    ) -> Result<Self, Box<dyn std::error::Error>> {
        let notifier = Arc::new(InProcessChangeNotifier::new());
        let command_repository = Arc::new(PgCommandRepository::new(pool.clone()));
        if let Some(operator) = &config.legal.operator {
            crate::api::legal::documents::check_operator(operator)?;
        }
        let decay_rate = domain::graph::decay_rate(config.ordering.half_life_trips);
        let command_sync_handler = Arc::new(domain::command::Handler::new(
            command_repository.clone(),
            notifier.clone(),
            decay_rate,
        ));
        let sharing_handler = Arc::new(domain::sharing::Handler::new(
            command_repository.clone(),
            notifier.clone(),
        ));
        let account_handler = Arc::new(domain::account::Handler::new(
            command_repository,
            sharing_handler.clone(),
            notifier.clone(),
        ));

        let refresh_token_key = STANDARD.decode(&config.auth.refresh_token_key)?;
        let auth_repository = PgAuthRepository::new(pool.clone(), &refresh_token_key)
            .map_err(|_| "auth.refresh_token_key must be 32 bytes, base64-encoded")?;
        let auth_handler = Arc::new(domain::auth::Handler::new(
            Arc::new(auth_repository),
            mailer,
            oidc_providers,
            Arc::new(webauthn(&config.auth.passkeys)?),
            account_handler,
            notifier,
        ));

        config.recommendations.validate()?;
        let item_handler = Arc::new(domain::item::Handler::new(
            Arc::new(PgItemRepository::new(pool.clone())),
            (&config.recommendations).into(),
        ));
        let debug_handler = Arc::new(domain::debug::Handler::new(
            Arc::new(PgOrderingInsightsRepository::new(pool)),
            decay_rate,
        ));

        let update_policy = Arc::new(
            domain::client::UpdatePolicy::new(
                config.clients.min_app_version.as_deref(),
                config.clients.recommended_app_version.as_deref(),
                config.clients.update_url.as_deref(),
            )
            .map_err(|error| match error {
                domain::client::InvalidUpdatePolicy::Version => {
                    "clients.*_app_version must look like 1.2.0+4"
                }
                domain::client::InvalidUpdatePolicy::Url => {
                    "clients.update_url must start with https://"
                }
            })?,
        );

        Ok(Self {
            config: Arc::new(config),
            update_policy,
            auth_handler,
            command_sync_handler,
            item_handler,
            debug_handler,
            sharing_handler,
        })
    }
}

fn webauthn(config: &Passkeys) -> Result<Webauthn, Box<dyn std::error::Error>> {
    let mut origins = config.origins.iter().map(|origin| Url::parse(origin));
    let first = origins
        .next()
        .ok_or("auth.passkeys.origins needs at least one origin")??;
    let mut builder = WebauthnBuilder::new(&config.rp_id, &first)?.rp_name(&config.rp_name);
    for origin in origins {
        builder = builder.append_allowed_origin(&origin?);
    }
    Ok(builder.build()?)
}
