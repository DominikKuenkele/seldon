use std::fmt::Display;

use axum::{
    Json,
    http::StatusCode,
    response::{IntoResponse, Response},
};
use serde::Serialize;

use crate::domain::error::StorageError;

tokio::task_local! {
    /// Set per request by `middleware::telemetry::trace_request`.
    pub static REFERENCE: String;
}

pub type ApiResult<T> = Result<T, ApiError>;

#[derive(Debug)]
pub struct ApiError {
    status: StatusCode,
    code: &'static str,
    cause: Option<String>,
}

#[derive(Serialize)]
struct ErrorBody {
    error: &'static str,
    #[serde(skip_serializing_if = "Option::is_none")]
    reference: Option<String>,
}

impl ApiError {
    pub fn new(status: StatusCode, code: &'static str) -> Self {
        Self {
            status,
            code,
            cause: None,
        }
    }

    pub fn internal(cause: impl Display) -> Self {
        Self {
            status: StatusCode::INTERNAL_SERVER_ERROR,
            code: "internal_error",
            cause: Some(cause.to_string()),
        }
    }

    pub fn not_found() -> Self {
        Self::new(StatusCode::NOT_FOUND, "not_found")
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        tracing::Span::current().record("error.code", self.code);
        let reference = REFERENCE.try_with(Clone::clone).ok();
        let status = self.status.as_u16();
        if self.status.is_server_error() {
            tracing::error!(
                status,
                code = self.code,
                cause = self.cause.as_deref().unwrap_or_default(),
                "request failed"
            );
        } else if self.status == StatusCode::TOO_MANY_REQUESTS {
            tracing::warn!(status, code = self.code, "request refused");
        } else {
            tracing::info!(status, code = self.code, "request refused");
        }
        let body = ErrorBody {
            error: self.code,
            reference: reference.filter(|_| self.status.is_server_error()),
        };
        let mut response = (self.status, Json(body)).into_response();
        response.extensions_mut().insert(ErrorCode(self.code));
        response
    }
}

/// Lets the request metrics count failures by code, not just by status.
#[derive(Clone, Copy)]
pub struct ErrorCode(pub &'static str);

impl From<StorageError> for ApiError {
    fn from(error: StorageError) -> Self {
        Self::internal(error)
    }
}
