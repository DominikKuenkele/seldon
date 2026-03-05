use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Database {
    pub host: String,
    pub port: u16,
    pub user: String,
    pub password: String,
    pub database: String,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Application {
    pub port: u16,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Tracing {
    pub level: String,
    pub format: String,
    pub target: bool,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Graph {
    pub random_starts: u64,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Session {
    pub ttl_seconds: i64,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct Config {
    pub application: Application,
    pub database: Database,
    pub tracing: Tracing,
    pub graph: Graph,
    pub session: Session,
}

impl Config {
    pub fn load(config_file: &str) -> Result<Self, config::ConfigError> {
        let config = config::Config::builder()
            .add_source(config::File::with_name(config_file))
            .build()?;

        config.try_deserialize()
    }
}
