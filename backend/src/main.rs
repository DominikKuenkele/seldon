use shopping::{config::Config, di::DIContainer, webserver};
use tracing_subscriber::{layer::SubscriberExt, util::SubscriberInitExt};

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let config = Config::load(&config_file()?)?;

    init_tracing(&config.tracing)?;

    let di_container = DIContainer::build(config).await?;

    webserver::start_webserver(di_container).await?;
    Ok(())
}

fn config_file() -> Result<String, &'static str> {
    let mut args = std::env::args().skip(1);
    match (args.next().as_deref(), args.next(), args.next()) {
        (Some("--config-file" | "-c"), Some(path), None) => Ok(path),
        _ => Err("usage: shopping --config-file <path>"),
    }
}

fn init_tracing(log_config: &shopping::config::Tracing) -> Result<(), Box<dyn std::error::Error>> {
    let env_filter = format!("shopping={0},tower_http=debug", log_config.level);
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
        "yaml" => {
            tracing_subscriber::registry()
                .with(env_filter)
                .with(
                    fmt_layer
                        .with_ansi(false)
                        .event_format(shopping::libs::log_format::YamlEventFormat),
                )
                .init();
        }
        _ => {
            tracing_subscriber::registry()
                .with(env_filter)
                .with(fmt_layer.pretty())
                .init();
        }
    }

    Ok(())
}
