use std::{collections::BTreeMap, sync::Arc};

use axum::{Json, extract::State};
use serde::Serialize;

use crate::config::Legal;

#[derive(Serialize)]
pub struct LegalResponse {
    imprint_urls: BTreeMap<String, String>,
    privacy_urls: BTreeMap<String, String>,
}

pub async fn legal(State(legal): State<Arc<Legal>>) -> Json<LegalResponse> {
    Json(LegalResponse {
        imprint_urls: legal.imprint_urls.clone(),
        privacy_urls: legal.privacy_urls.clone(),
    })
}
