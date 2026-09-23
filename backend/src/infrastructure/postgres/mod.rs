//! Postgres implementations of the domain's repository traits.

use sqlx::{PgPool, postgres::PgPoolOptions};

use crate::config::Postgres;

pub mod auth;
pub mod command;
pub mod debug;
pub mod item;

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
