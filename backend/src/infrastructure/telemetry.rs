use std::time::Duration;

use opentelemetry::{KeyValue, global, trace::TracerProvider as _};
use opentelemetry_otlp::{LogExporter, MetricExporter, SpanExporter, WithExportConfig};
use opentelemetry_sdk::{
    Resource,
    logs::SdkLoggerProvider,
    metrics::{PeriodicReader, SdkMeterProvider},
    trace::{Sampler, SdkTracer, SdkTracerProvider},
};

use super::tls;

const SERVICE_NAME: &str = "seldon-backend";
/// Grafana's `$__rate_interval` assumes Prometheus' usual 15 s scrape; the SDK's 60 s
/// default leaves rate windows without two samples.
const METRIC_EXPORT_INTERVAL: Duration = Duration::from_secs(15);

/// The delivery version CI builds in (`<date>-<pipeline>`); Cargo.toml's for local builds.
fn service_version() -> &'static str {
    match option_env!("SELDON_VERSION") {
        Some(version) if !version.is_empty() => version,
        _ => env!("CARGO_PKG_VERSION"),
    }
}

pub struct Telemetry {
    tracers: SdkTracerProvider,
    loggers: SdkLoggerProvider,
    meters: SdkMeterProvider,
}

impl Telemetry {
    pub fn start(
        endpoint: &str,
        environment: Option<&str>,
        trace_sample_ratio: f64,
    ) -> Result<Self, Box<dyn std::error::Error>> {
        if !(0.0..=1.0).contains(&trace_sample_ratio) {
            return Err("tracing.trace_sample_ratio must be between 0 and 1".into());
        }
        tls::install_crypto_provider();
        let endpoint = endpoint.trim_end_matches('/');
        let resource = Resource::builder()
            .with_service_name(SERVICE_NAME)
            .with_attributes(
                [
                    Some(KeyValue::new("service.version", service_version())),
                    environment
                        .map(|name| KeyValue::new("deployment.environment.name", name.to_string())),
                ]
                .into_iter()
                .flatten(),
            )
            .build();

        let tracers = SdkTracerProvider::builder()
            .with_resource(resource.clone())
            .with_sampler(Sampler::ParentBased(Box::new(Sampler::TraceIdRatioBased(
                trace_sample_ratio,
            ))))
            .with_batch_exporter(
                SpanExporter::builder()
                    .with_http()
                    .with_endpoint(format!("{endpoint}/v1/traces"))
                    .build()?,
            )
            .build();
        let loggers = SdkLoggerProvider::builder()
            .with_resource(resource.clone())
            .with_batch_exporter(
                LogExporter::builder()
                    .with_http()
                    .with_endpoint(format!("{endpoint}/v1/logs"))
                    .build()?,
            )
            .build();
        let meters = SdkMeterProvider::builder()
            .with_resource(resource)
            .with_reader(
                PeriodicReader::builder(
                    MetricExporter::builder()
                        .with_http()
                        .with_endpoint(format!("{endpoint}/v1/metrics"))
                        .build()?,
                )
                .with_interval(METRIC_EXPORT_INTERVAL)
                .build(),
            )
            .build();
        global::set_meter_provider(meters.clone());

        Ok(Self {
            tracers,
            loggers,
            meters,
        })
    }

    pub fn tracer(&self) -> SdkTracer {
        self.tracers.tracer(SERVICE_NAME)
    }

    pub fn logger_provider(&self) -> &SdkLoggerProvider {
        &self.loggers
    }

    /// Sends what's still buffered; without it the last seconds before exit are lost.
    pub fn shutdown(&self) {
        let _ = self.tracers.shutdown();
        let _ = self.loggers.shutdown();
        let _ = self.meters.shutdown();
    }
}
