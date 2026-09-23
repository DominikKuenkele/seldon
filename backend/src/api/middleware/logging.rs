use axum::{
    body::{Body, Bytes},
    extract::Request,
    middleware::Next,
    response::Response,
};

const REDACTED: &str = "***";

/// Logs request and response bodies at debug level. Only meant for JSON
/// endpoints: non-JSON bodies (e.g. the protobuf sync routes) are logged
/// as-is via lossy UTF-8, which is unreadable, so those routes log their
/// already-decoded structs directly in the handler instead.
pub async fn log_body(request: Request, next: Next) -> Response {
    let (parts, body) = request.into_parts();
    let bytes = to_bytes(body).await;
    log_json("request", &bytes);
    let request = Request::from_parts(parts, Body::from(bytes));

    let response = next.run(request).await;

    let (parts, body) = response.into_parts();
    let bytes = to_bytes(body).await;
    log_json("response", &bytes);
    Response::from_parts(parts, Body::from(bytes))
}

async fn to_bytes(body: Body) -> Bytes {
    axum::body::to_bytes(body, usize::MAX).await.unwrap_or_default()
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
                if key.to_lowercase().contains("password") {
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
