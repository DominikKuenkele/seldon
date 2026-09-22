use std::sync::Arc;

use crate::{config::config::Config, domain, libs::postgres};

pub struct DIContainer {
    pub config: Arc<Config>,
    pub auth_handler: Arc<domain::postgres_auth::Handler>,
    pub command_sync_handler: Arc<domain::command::Handler>,
    pub item_handler: Arc<domain::item::Handler>,
}

impl DIContainer {
    pub async fn build(config: Config) -> Result<Self, Box<dyn std::error::Error>> {
        let pool = postgres::connect(&config.postgres).await?;
        let auth_handler = Arc::new(domain::postgres_auth::Handler::new(
            pool.clone(),
            config.session.ttl_seconds,
        ));
        let command_sync_handler = Arc::new(domain::command::Handler::new(pool.clone()));
        let item_handler = Arc::new(domain::item::Handler::new(pool));

        Ok(Self {
            config: Arc::new(config),
            auth_handler,
            command_sync_handler,
            item_handler,
        })
    }
}
