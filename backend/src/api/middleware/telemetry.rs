use std::time::Instant;

use axum::{
    extract::{MatchedPath, Request},
    http::HeaderValue,
    middleware::Next,
    response::Response,
};
use opentelemetry::{KeyValue, trace::TraceContextExt};
use tracing::Instrument;
use tracing_opentelemetry::OpenTelemetrySpanExt;
use uuid::Uuid;

use crate::{
    api::error::{ErrorCode, REFERENCE},
    domain::telemetry::HTTP_REQUEST_DURATION,
};

pub const TRACE_ID_HEADER: &str = "x-trace-id";

pub async fn trace_request(request: Request, next: Next) -> Response {
    let method = request.method().to_string();
    let route = request
        .extensions()
        .get::<MatchedPath>()
        .map_or("unmatched", MatchedPath::as_str)
        .to_string();
    let span = tracing::info_span!(
        "http_request",
        otel.name = format!("{method} {route}"),
        otel.kind = "server",
        otel.status_code = tracing::field::Empty,
        http.request.method = %method,
        http.route = %route,
        http.response.status_code = tracing::field::Empty,
        reference = tracing::field::Empty,
        enduser.id = tracing::field::Empty,
        error.code = tracing::field::Empty,
        sync.commands = tracing::field::Empty,
        client.platform = tracing::field::Empty,
        client.version = tracing::field::Empty,
    );
    let reference = reference(&span);
    span.record("reference", &reference);

    let started = Instant::now();
    let mut response = REFERENCE
        .scope(
            reference.clone(),
            next.run(request).instrument(span.clone()),
        )
        .await;
    let elapsed = started.elapsed();
    if let Ok(value) = HeaderValue::from_str(&reference) {
        response.headers_mut().insert(TRACE_ID_HEADER, value);
    }

    let status = response.status().as_u16();
    span.record("http.response.status_code", status);
    if response.status().is_server_error() {
        span.record("otel.status_code", "ERROR");
    }
    span.in_scope(|| {
        tracing::debug!(status, latency_ms = elapsed.as_millis(), "request finished");
    });
    let mut attributes = vec![
        KeyValue::new("http.route", route),
        KeyValue::new("http.request.method", method),
        KeyValue::new("http.response.status_code", i64::from(status)),
    ];
    if let Some(ErrorCode(code)) = response.extensions().get::<ErrorCode>() {
        attributes.push(KeyValue::new("error.code", *code));
    }
    HTTP_REQUEST_DURATION.record(elapsed.as_secs_f64(), &attributes);
    response
}

fn reference(span: &tracing::Span) -> String {
    let context = span.context();
    let span_context = context.span().span_context().clone();
    if span_context.is_valid() {
        span_context.trace_id().to_string()
    } else {
        Uuid::new_v4().simple().to_string()
    }
}
