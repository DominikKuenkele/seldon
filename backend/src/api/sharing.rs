use std::sync::Arc;

use axum::{
    Extension, Json,
    extract::{Path, State},
    http::StatusCode,
    response::{IntoResponse, Response},
};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::{
    api::middleware::auth::AuthState,
    domain::sharing::{Handler, SharingError},
    entities::membership::{Member, SharedEntity},
};

#[derive(Debug, Deserialize)]
pub struct AddMemberRequest {
    pub email: String,
}

#[derive(Debug, Serialize)]
pub struct MemberResponse {
    pub user_id: Uuid,
    pub email: Option<String>,
}

impl From<Member> for MemberResponse {
    fn from(member: Member) -> Self {
        Self {
            user_id: member.user_id,
            email: member.email,
        }
    }
}

#[derive(Debug, Serialize)]
struct ErrorResponse {
    error: &'static str,
}

pub async fn contacts(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> Response {
    match handler.contacts(auth.user_id).await {
        Ok(contacts) => Json(
            contacts
                .into_iter()
                .map(MemberResponse::from)
                .collect::<Vec<_>>(),
        )
        .into_response(),
        Err(error) => error_response(error),
    }
}

pub async fn list_basket_members(
    state: State<Arc<Handler>>,
    auth: Extension<AuthState>,
    Path(id): Path<Uuid>,
) -> Response {
    list(state, auth, SharedEntity::Basket(id)).await
}

pub async fn list_shop_members(
    state: State<Arc<Handler>>,
    auth: Extension<AuthState>,
    Path(id): Path<Uuid>,
) -> Response {
    list(state, auth, SharedEntity::Shop(id)).await
}

pub async fn add_basket_member(
    state: State<Arc<Handler>>,
    auth: Extension<AuthState>,
    Path(id): Path<Uuid>,
    request: Json<AddMemberRequest>,
) -> Response {
    add(state, auth, SharedEntity::Basket(id), request).await
}

pub async fn add_shop_member(
    state: State<Arc<Handler>>,
    auth: Extension<AuthState>,
    Path(id): Path<Uuid>,
    request: Json<AddMemberRequest>,
) -> Response {
    add(state, auth, SharedEntity::Shop(id), request).await
}

pub async fn remove_basket_member(
    state: State<Arc<Handler>>,
    auth: Extension<AuthState>,
    Path((id, member_id)): Path<(Uuid, Uuid)>,
) -> Response {
    remove(state, auth, SharedEntity::Basket(id), member_id).await
}

pub async fn remove_shop_member(
    state: State<Arc<Handler>>,
    auth: Extension<AuthState>,
    Path((id, member_id)): Path<(Uuid, Uuid)>,
) -> Response {
    remove(state, auth, SharedEntity::Shop(id), member_id).await
}

async fn list(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    entity: SharedEntity,
) -> Response {
    match handler.list(auth.user_id, entity).await {
        Ok(members) => Json(
            members
                .into_iter()
                .map(MemberResponse::from)
                .collect::<Vec<_>>(),
        )
        .into_response(),
        Err(error) => error_response(error),
    }
}

async fn add(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    entity: SharedEntity,
    Json(request): Json<AddMemberRequest>,
) -> Response {
    match handler.add(auth.user_id, entity, &request.email).await {
        Ok(()) => StatusCode::NO_CONTENT.into_response(),
        Err(error) => error_response(error),
    }
}

async fn remove(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    entity: SharedEntity,
    member_id: Uuid,
) -> Response {
    match handler.remove(auth.user_id, entity, member_id).await {
        Ok(()) => StatusCode::NO_CONTENT.into_response(),
        Err(error) => error_response(error),
    }
}

fn error_response(error: SharingError) -> Response {
    match error {
        SharingError::NotFound => StatusCode::NOT_FOUND.into_response(),
        SharingError::UserNotFound => (
            StatusCode::NOT_FOUND,
            Json(ErrorResponse {
                error: "user_not_found",
            }),
        )
            .into_response(),
        SharingError::LoginRequired => (
            StatusCode::FORBIDDEN,
            Json(ErrorResponse {
                error: "login_required",
            }),
        )
            .into_response(),
        SharingError::Storage(error) => {
            tracing::error!("Sharing failed: {error}");
            StatusCode::INTERNAL_SERVER_ERROR.into_response()
        }
    }
}
