use std::sync::Arc;

use crate::{
    config::config::Config, domain::item::Handler, infrastructure::item::Repository, libs::database,
};

pub struct DIContainer {
    pub config: Arc<Config>,
    pub item_handler: Arc<Handler>,
}

impl DIContainer {
    pub async fn build(config: Config) -> Result<Self, Box<dyn std::error::Error>> {
        let db = database::new(&config.database).await?;
        let repository = Arc::new(Repository::new(db));
        let handler = Arc::new(Handler::new(repository));

        Ok(Self {
            config: Arc::new(config),
            item_handler: handler,
        })
    }
}
