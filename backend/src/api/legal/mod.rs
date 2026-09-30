use std::{collections::BTreeMap, sync::Arc};

use axum::{
    Json,
    extract::{Query, State},
    http::{HeaderMap, header},
    response::{IntoResponse, Response},
};
use serde::{Deserialize, Serialize};

use crate::{api::error::ApiError, config::Config};

pub mod documents;

use documents::{Document, LegalDocuments, PRIVACY_LANGUAGES};

pub struct LegalState {
    links: LegalResponse,
    documents: Option<LegalDocuments>,
}

impl LegalState {
    pub fn new(config: &Config) -> Arc<Self> {
        let documents = LegalDocuments::new(config);
        let has_pages = documents.is_some();
        Arc::new(Self {
            links: LegalResponse {
                imprint_urls: configured_or_own(&config.legal.imprint_urls, has_pages, || {
                    BTreeMap::from([("de".to_string(), "/legal/imprint".to_string())])
                }),
                privacy_urls: configured_or_own(&config.legal.privacy_urls, has_pages, || {
                    PRIVACY_LANGUAGES
                        .iter()
                        .map(|language| {
                            (
                                (*language).to_string(),
                                format!("/legal/privacy?lang={language}"),
                            )
                        })
                        .collect()
                }),
            },
            documents,
        })
    }
}

fn configured_or_own(
    configured: &BTreeMap<String, String>,
    has_pages: bool,
    own: impl FnOnce() -> BTreeMap<String, String>,
) -> BTreeMap<String, String> {
    match (configured.is_empty(), has_pages) {
        (false, _) => configured.clone(),
        (true, true) => own(),
        (true, false) => BTreeMap::new(),
    }
}

#[derive(Clone, Serialize)]
pub struct LegalResponse {
    imprint_urls: BTreeMap<String, String>,
    privacy_urls: BTreeMap<String, String>,
}

#[derive(Deserialize)]
pub struct PrivacyQuery {
    #[serde(default)]
    lang: String,
}

pub async fn legal(State(state): State<Arc<LegalState>>) -> Json<LegalResponse> {
    Json(state.links.clone())
}

pub async fn imprint(State(state): State<Arc<LegalState>>, headers: HeaderMap) -> Response {
    page(
        state.documents.as_ref().map(LegalDocuments::imprint),
        &headers,
    )
}

pub async fn privacy(
    State(state): State<Arc<LegalState>>,
    Query(query): Query<PrivacyQuery>,
    headers: HeaderMap,
) -> Response {
    page(
        state
            .documents
            .as_ref()
            .map(|documents| documents.privacy(&query.lang)),
        &headers,
    )
}

fn page(rendered: Option<Result<Document, minijinja::Error>>, headers: &HeaderMap) -> Response {
    let document = match rendered {
        None => return ApiError::not_found().into_response(),
        Some(Err(error)) => return ApiError::internal(error).into_response(),
        Some(Ok(document)) => document,
    };
    let wants_markdown = headers
        .get(header::ACCEPT)
        .and_then(|accept| accept.to_str().ok())
        .is_some_and(|accept| accept.contains("text/markdown"));
    if wants_markdown {
        return (
            [(header::CONTENT_TYPE, "text/markdown; charset=utf-8")],
            document.markdown,
        )
            .into_response();
    }
    (
        [
            (header::CONTENT_TYPE, "text/html; charset=utf-8"),
            (
                header::CONTENT_SECURITY_POLICY,
                "default-src 'none'; style-src 'unsafe-inline'",
            ),
        ],
        document.to_html(),
    )
        .into_response()
}
