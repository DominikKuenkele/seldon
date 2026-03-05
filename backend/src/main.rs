use crate::{config::config::Config, di::DIContainer};
use clap::Parser;
use tracing_subscriber::{layer::SubscriberExt, util::SubscriberInitExt};

mod api;
mod config;
mod di;
mod domain;
mod entities;
mod infrastructure;
mod libs;
mod middleware;
mod webserver;

#[derive(Parser, Debug)]
#[command(name = "shopping")]
#[command(about = "Shopping application", long_about = None)]
struct Args {
    #[arg(short, long)]
    config_file: String,
}

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args = Args::parse();
    let config = Config::load(&args.config_file)?;

    init_tracing(&config.tracing)?;

    let di_container = DIContainer::build(config).await?;

    webserver::start_webserver(di_container).await?;
    Ok(())
}

fn init_tracing(log_config: &config::config::Tracing) -> Result<(), Box<dyn std::error::Error>> {
    let env_filter = format!("shopping={0},tower_http={0}", log_config.level);
    let env_filter = tracing_subscriber::EnvFilter::try_new(env_filter)?;

    let fmt_layer = tracing_subscriber::fmt::layer().with_target(log_config.target);

    match log_config.format.as_str() {
        "json" => {
            tracing_subscriber::registry()
                .with(env_filter)
                .with(fmt_layer.json())
                .init();
        }
        "compact" => {
            tracing_subscriber::registry()
                .with(env_filter)
                .with(fmt_layer.compact())
                .init();
        }
        "pretty" | _ => {
            tracing_subscriber::registry()
                .with(env_filter)
                .with(fmt_layer.pretty())
                .init();
        }
    }

    Ok(())
}
