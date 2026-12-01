use std::sync::Arc;

use axum::{
    extract::{Request, State},
    http::{HeaderName, HeaderValue, StatusCode, header::UPGRADE},
    middleware::Next,
    response::{IntoResponse, Response},
};
use opentelemetry::KeyValue;

use crate::{
    api::error::ApiError,
    domain::{client::UpdatePolicy, telemetry::CLIENT_REQUESTS},
    entities::client::{Client, UpdateNeed},
};

pub const CLIENT_HEADER: HeaderName = HeaderName::from_static("x-seldon-client");
pub const UPDATE_HEADER: HeaderName = HeaderName::from_static("x-seldon-update");
pub const UPDATE_URL_HEADER: HeaderName = HeaderName::from_static("x-seldon-update-url");

pub async fn identify_client(
    State(policy): State<Arc<UpdatePolicy>>,
    mut request: Request,
    next: Next,
) -> Response {
    let header = request.headers().get(CLIENT_HEADER).map(|value| {
        value
            .to_str()
            .ok()
            .and_then(|value| value.parse::<Client>().ok())
    });
    let client = header.flatten();
    let (platform, version) = match (header, client) {
        (None, _) => ("unknown", "unknown".to_owned()),
        (Some(_), None) => ("invalid", "invalid".to_owned()),
        (Some(_), Some(client)) => (client.platform.as_str(), client.version.to_string()),
    };
    let span = tracing::Span::current();
    span.record("client.platform", platform);
    span.record("client.version", version.as_str());
    // Browsers can't add headers to a WebSocket handshake, so live updates would all
    // count as apps without a version.
    if !request.headers().contains_key(UPGRADE) {
        CLIENT_REQUESTS.add(
            1,
            &[
                KeyValue::new("client.platform", platform),
                KeyValue::new("client.version", version),
            ],
        );
    }

    let need = policy.need(client);
    if let Some(client) = client {
        request.extensions_mut().insert(client);
    }
    request.extensions_mut().insert(need);
    let mut response = next.run(request).await;
    let hint = match need {
        UpdateNeed::None => return response,
        UpdateNeed::Recommended => "recommended",
        UpdateNeed::Required => "required",
    };
    let headers = response.headers_mut();
    headers.insert(UPDATE_HEADER, HeaderValue::from_static(hint));
    if let Ok(url) = HeaderValue::from_str(policy.update_url()) {
        headers.insert(UPDATE_URL_HEADER, url);
    }
    response
}

pub async fn require_supported_app(request: Request, next: Next) -> Response {
    if request.extensions().get::<UpdateNeed>() == Some(&UpdateNeed::Required) {
        return ApiError::new(StatusCode::UPGRADE_REQUIRED, "app_outdated").into_response();
    }
    next.run(request).await
}
