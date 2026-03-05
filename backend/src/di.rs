use std::sync::Arc;

use crate::{config::config::Config, domain, infrastructure, libs::database};

pub struct DIContainer {
    pub config: Arc<Config>,
    pub item_handler: Arc<domain::item::Handler>,
    pub basket_handler: Arc<domain::basket::Handler>,
    pub shop_handler: Arc<domain::shop::Handler>,
    pub auth_handler: Arc<domain::auth::Handler>,
}

impl DIContainer {
    pub async fn build(config: Config) -> Result<Self, Box<dyn std::error::Error>> {
        let db = Arc::new(database::new(&config.database).await?);

        let graph_service = Arc::new(domain::graph::Service::new(&config.graph));

        let item_repository = Arc::new(infrastructure::item::Repository::new(db.clone()));
        let shop_repository = Arc::new(infrastructure::shop::Repository::new(db.clone()));
        let basket_repository = Arc::new(infrastructure::basket::Repository::new(db.clone()));
        let item_handler = Arc::new(domain::item::Handler::new(
            item_repository.clone(),
            shop_repository.clone(),
            basket_repository.clone(),
        ));

        let shop_handler = Arc::new(domain::shop::Handler::new(shop_repository.clone()));

        let basket_handler = Arc::new(domain::basket::Handler::new(
            basket_repository.clone(),
            item_repository.clone(),
            shop_repository.clone(),
            graph_service.clone(),
        ));

        let session_store = Arc::new(infrastructure::session::SessionStore::new(
            db.clone(),
            config.session.ttl_seconds,
        ));
        let user_repository = Arc::new(infrastructure::user::Repository::new(db.clone()));
        let auth_handler = Arc::new(domain::auth::Handler::new(
            user_repository.clone(),
            session_store.clone(),
        ));

        Ok(Self {
            config: Arc::new(config),
            item_handler: item_handler,
            basket_handler: basket_handler,
            shop_handler: shop_handler,
            auth_handler: auth_handler,
        })
    }
}
