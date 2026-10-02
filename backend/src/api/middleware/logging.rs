use axum::{body::Body, extract::Request, http::StatusCode, middleware::Next, response::Response};

use crate::api::{MAX_REQUEST_BYTES, error::ApiError};

const REDACTED: &str = "***";
const SECRET_KEYS: &[&str] = &["password", "token", "code", "secret", "otpauth_url"];

/// Only for JSON endpoints; the protobuf routes log their decoded structs instead.
pub async fn log_body(request: Request, next: Next) -> Result<Response, ApiError> {
    if !tracing::enabled!(tracing::Level::DEBUG) {
        return Ok(next.run(request).await);
    }

    let (parts, body) = request.into_parts();
    let bytes = axum::body::to_bytes(body, MAX_REQUEST_BYTES)
        .await
        .map_err(|_| ApiError::new(StatusCode::PAYLOAD_TOO_LARGE, "request_too_large"))?;
    log_json("request", &bytes);
    let request = Request::from_parts(parts, Body::from(bytes));

    let response = next.run(request).await;

    let (parts, body) = response.into_parts();
    let bytes = axum::body::to_bytes(body, usize::MAX)
        .await
        .unwrap_or_default();
    log_json("response", &bytes);
    Ok(Response::from_parts(parts, Body::from(bytes)))
}

fn log_json(direction: &str, bytes: &[u8]) {
    if bytes.is_empty() {
        return;
    }

    match serde_json::from_slice::<serde_json::Value>(bytes) {
        Ok(mut value) => {
            redact(&mut value);
            let pretty = serde_json::to_string_pretty(&value).unwrap_or_default();
            tracing::debug!("{direction} body:\n{pretty}");
        }
        Err(_) => {
            tracing::debug!("{direction} body: {}", String::from_utf8_lossy(bytes));
        }
    }
}

fn redact(value: &mut serde_json::Value) {
    match value {
        serde_json::Value::Object(map) => {
            for (key, v) in map.iter_mut() {
                let key = key.to_lowercase();
                if SECRET_KEYS.iter().any(|secret| key.contains(secret)) {
                    *v = serde_json::Value::String(REDACTED.to_string());
                } else {
                    redact(v);
                }
            }
        }
        serde_json::Value::Array(items) => items.iter_mut().for_each(redact),
        _ => {}
    }
}
