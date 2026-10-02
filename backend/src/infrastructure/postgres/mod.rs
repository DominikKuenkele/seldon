use sqlx::{PgPool, postgres::PgPoolOptions};

use crate::config::Postgres;

pub mod auth;
pub mod command;
mod consumptions;
pub mod debug;
mod enums;
pub mod item;
pub mod metrics;

pub use auth::PgAuthRepository;
pub use command::PgCommandRepository;
pub use debug::PgOrderingInsightsRepository;
pub use item::PgItemRepository;

pub async fn connect(config: &Postgres) -> Result<PgPool, sqlx::Error> {
    let pool = PgPoolOptions::new()
        .max_connections(config.max_connections)
        .connect(&config.database_url)
        .await?;

    sqlx::migrate!("./migrations").run(&pool).await?;
    Ok(pool)
}
