use std::sync::Arc;

use sqlx::PgPool;

use crate::{
    config::Config,
    domain,
    infrastructure::notification::InProcessChangeNotifier,
    infrastructure::postgres::{
        self, PgAuthRepository, PgCommandRepository, PgItemRepository, PgOrderingInsightsRepository,
    },
};

pub struct DIContainer {
    pub config: Arc<Config>,
    pub auth_handler: Arc<domain::auth::Handler>,
    pub command_sync_handler: Arc<domain::command::Handler>,
    pub item_handler: Arc<domain::item::Handler>,
    pub debug_handler: Arc<domain::debug::Handler>,
    pub sharing_handler: Arc<domain::sharing::Handler>,
}

impl DIContainer {
    pub async fn build(config: Config) -> Result<Self, Box<dyn std::error::Error>> {
        let pool = postgres::connect(&config.postgres).await?;
        Ok(Self::with_pool(config, pool))
    }

    pub fn with_pool(config: Config, pool: PgPool) -> Self {
        let notifier = Arc::new(InProcessChangeNotifier::new());
        let auth_handler = Arc::new(domain::auth::Handler::new(
            Arc::new(PgAuthRepository::new(pool.clone())),
            notifier.clone(),
            config.session.ttl_seconds,
        ));
        let command_repository = Arc::new(PgCommandRepository::new(pool.clone()));
        let command_sync_handler = Arc::new(domain::command::Handler::new(
            command_repository.clone(),
            notifier.clone(),
        ));
        let sharing_handler = Arc::new(domain::sharing::Handler::new(command_repository, notifier));
        let item_handler = Arc::new(domain::item::Handler::new(Arc::new(PgItemRepository::new(
            pool.clone(),
        ))));
        let debug_handler = Arc::new(domain::debug::Handler::new(Arc::new(
            PgOrderingInsightsRepository::new(pool),
        )));

        Self {
            config: Arc::new(config),
            auth_handler,
            command_sync_handler,
            item_handler,
            debug_handler,
            sharing_handler,
        }
    }
}
