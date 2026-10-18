use opentelemetry_appender_tracing::layer::OpenTelemetryTracingBridge;
use seldon::{
    api::legal::documents::LegalDocuments, config::Config, di::DIContainer,
    infrastructure::telemetry::Telemetry, webserver,
};
use tracing_subscriber::{layer::SubscriberExt, util::SubscriberInitExt};

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let (config_file, mode) = arguments()?;
    let config = Config::load(&config_file)?;
    if mode == Mode::Healthcheck {
        return webserver::healthcheck(config.application.port).await;
    }
    if mode == Mode::LegalRecord {
        let documents = LegalDocuments::new(&config).ok_or("the config has no legal.operator")?;
        std::io::Write::write_all(&mut std::io::stdout(), documents.record()?.as_bytes())?;
        return Ok(());
    }

    let telemetry = match &config.tracing.otlp_endpoint {
        Some(endpoint) => Some(Telemetry::start(
            endpoint,
            config.tracing.environment.as_deref(),
            config.tracing.trace_sample_ratio,
        )?),
        None => None,
    };
    init_tracing(&config.tracing, telemetry.as_ref())?;

    let di_container = DIContainer::build(config).await?;
    let served = webserver::start_webserver(di_container).await;

    if let Some(telemetry) = telemetry {
        telemetry.shutdown();
    }
    served
}

#[derive(PartialEq)]
enum Mode {
    Serve,
    LegalRecord,
    Healthcheck,
}

/// `--legal-record` prints the Art. 30 record for this config instead of serving;
/// `healthcheck` fails unless the backend on the configured port answers.
fn arguments() -> Result<(String, Mode), &'static str> {
    let mut args = std::env::args().skip(1);
    match (
        args.next().as_deref(),
        args.next(),
        args.next().as_deref(),
        args.next(),
    ) {
        (Some("--config-file" | "-c"), Some(path), None, None) => Ok((path, Mode::Serve)),
        (Some("--config-file" | "-c"), Some(path), Some("--legal-record"), None) => {
            Ok((path, Mode::LegalRecord))
        }
        (Some("--config-file" | "-c"), Some(path), Some("healthcheck"), None) => {
            Ok((path, Mode::Healthcheck))
        }
        _ => Err("usage: seldon --config-file <path> [--legal-record | healthcheck]"),
    }
}

fn init_tracing(
    log_config: &seldon::config::Tracing,
    telemetry: Option<&Telemetry>,
) -> Result<(), Box<dyn std::error::Error>> {
    let env_filter = format!("seldon={}", log_config.level);
    let env_filter = tracing_subscriber::EnvFilter::try_new(env_filter)?;
    let registry = tracing_subscriber::registry()
        .with(env_filter)
        .with(telemetry.map(|t| tracing_opentelemetry::layer().with_tracer(t.tracer())))
        .with(telemetry.map(|t| OpenTelemetryTracingBridge::new(t.logger_provider())));

    let fmt_layer = tracing_subscriber::fmt::layer().with_target(log_config.target);

    match log_config.format.as_str() {
        "json" => {
            registry.with(fmt_layer.json()).init();
        }
        "compact" => {
            registry.with(fmt_layer.compact()).init();
        }
        "yaml" => {
            registry
                .with(
                    fmt_layer
                        .with_ansi(false)
                        .event_format(seldon::libs::log_format::YamlEventFormat),
                )
                .init();
        }
        _ => {
            registry.with(fmt_layer.pretty()).init();
        }
    }

    Ok(())
}
