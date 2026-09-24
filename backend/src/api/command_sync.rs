use std::sync::Arc;

use axum::{
    Extension,
    body::Bytes,
    extract::State,
    http::{StatusCode, header},
    response::IntoResponse,
};
use prost::Message;
use uuid::Uuid;

use crate::{
    api::{
        middleware::auth::AuthState,
        protocol::sync::{
            BasketChange, BasketItemSnapshot as WireBasketItemSnapshot,
            BasketSnapshot as WireBasketSnapshot, ChangeEnvelope, ChangeOperation, CommandEnvelope,
            CommandResult, CommandStatus, PullChangesRequest, PullChangesResponse,
            PushCommandsRequest, PushCommandsResponse, ShopChange,
            ShopSnapshot as WireShopSnapshot, change_envelope, command_envelope,
        },
    },
    domain::command::Handler,
    entities::{
        basket::BasketSnapshot,
        command::{Command, CommandOutcome, RejectionCode},
        shop::ShopSnapshot,
        sync::{Change, ChangedEntity, ChangesPage},
    },
};

pub async fn push(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    body: Bytes,
) -> impl IntoResponse {
    let request = match PushCommandsRequest::decode(body) {
        Ok(request) => request,
        Err(error) => {
            tracing::warn!("Invalid protobuf command request: {error}");
            return StatusCode::BAD_REQUEST.into_response();
        }
    };
    tracing::debug!(?request, "push request");

    let mut results = Vec::with_capacity(request.commands.len());
    for envelope in request.commands {
        // A malformed envelope is a client error, not a server failure:
        // reject it so the batch keeps processing and the client stops
        // retrying it forever.
        let outcome = match to_domain(&envelope) {
            Ok((command_id, command)) => {
                match handler.execute(auth.user_id, command_id, &command).await {
                    Ok(outcome) => outcome,
                    Err(error) => {
                        tracing::error!(
                            "Failed to execute command {}: {error:?}",
                            envelope.command_id
                        );
                        return StatusCode::INTERNAL_SERVER_ERROR.into_response();
                    }
                }
            }
            Err(rejection) => rejection,
        };
        results.push(to_wire_result(envelope.command_id, outcome));
    }

    let response = PushCommandsResponse { results };
    tracing::debug!(?response, "push response");

    let body = response.encode_to_vec();
    ([(header::CONTENT_TYPE, "application/x-protobuf")], body).into_response()
}

pub async fn pull(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    body: Bytes,
) -> impl IntoResponse {
    let request = match PullChangesRequest::decode(body) {
        Ok(request) => request,
        Err(error) => {
            tracing::warn!("Invalid protobuf pull request: {error}");
            return StatusCode::BAD_REQUEST.into_response();
        }
    };
    tracing::debug!(?request, "pull request");

    match handler
        .pull_changes(auth.user_id, request.after_cursor, request.limit)
        .await
    {
        Ok(page) => {
            let response = to_wire_page(page);
            tracing::debug!(?response, "pull response");
            let body = response.encode_to_vec();
            ([(header::CONTENT_TYPE, "application/x-protobuf")], body).into_response()
        }
        Err(error) => {
            tracing::error!("Failed to pull changes: {error:?}");
            StatusCode::INTERNAL_SERVER_ERROR.into_response()
        }
    }
}

/// Parses a wire command into its domain form, or the rejection to send
/// back if the client supplied something malformed.
pub fn to_domain(envelope: &CommandEnvelope) -> Result<(Uuid, Command), CommandOutcome> {
    let command_id = Uuid::parse_str(&envelope.command_id).map_err(|_| {
        CommandOutcome::rejected(
            RejectionCode::InvalidCommandId,
            "command_id is not a valid UUID",
        )
    })?;
    let command = envelope.command.as_ref().ok_or_else(|| {
        CommandOutcome::rejected(RejectionCode::MissingCommand, "Command payload is empty")
    })?;

    let command = match command {
        command_envelope::Command::CreateBasket(command) => Command::CreateBasket {
            basket_id: parse_id(&command.basket_id)?,
            name: command.name.clone(),
        },
        command_envelope::Command::DeleteBasket(command) => Command::DeleteBasket {
            basket_id: parse_id(&command.basket_id)?,
            expected_version: command.expected_version,
        },
        command_envelope::Command::CreateShop(command) => Command::CreateShop {
            shop_id: parse_id(&command.shop_id)?,
            name: command.name.clone(),
        },
        command_envelope::Command::DeleteShop(command) => Command::DeleteShop {
            shop_id: parse_id(&command.shop_id)?,
            expected_version: command.expected_version,
        },
        command_envelope::Command::AddBasketItem(command) => Command::AddBasketItem {
            basket_id: parse_id(&command.basket_id)?,
            basket_item_id: parse_id(&command.basket_item_id)?,
            item_name: command.item_name.clone(),
            expected_basket_version: command.expected_basket_version,
        },
        command_envelope::Command::RemoveBasketItem(command) => Command::RemoveBasketItem {
            basket_id: parse_id(&command.basket_id)?,
            basket_item_id: parse_id(&command.basket_item_id)?,
            expected_basket_version: command.expected_basket_version,
        },
        command_envelope::Command::ConsumeBasketItem(command) => Command::ConsumeBasketItem {
            basket_id: parse_id(&command.basket_id)?,
            basket_item_id: parse_id(&command.basket_item_id)?,
            shop_id: parse_id(&command.shop_id)?,
            expected_basket_version: command.expected_basket_version,
            consumed_at_ms: envelope.client_timestamp_ms,
        },
    };
    Ok((command_id, command))
}

fn parse_id(value: &str) -> Result<Uuid, CommandOutcome> {
    Uuid::parse_str(value).map_err(|_| {
        CommandOutcome::rejected(
            RejectionCode::InvalidEntityId,
            "One or more entity ids are not valid UUIDs",
        )
    })
}

fn to_wire_result(command_id: String, outcome: CommandOutcome) -> CommandResult {
    match outcome {
        CommandOutcome::Accepted => CommandResult {
            command_id,
            status: CommandStatus::Accepted as i32,
            rejection_code: String::new(),
            rejection_message: String::new(),
        },
        CommandOutcome::Rejected { code, message } => CommandResult {
            command_id,
            status: CommandStatus::Rejected as i32,
            rejection_code: code.as_str().to_string(),
            rejection_message: message,
        },
    }
}

fn to_wire_page(page: ChangesPage) -> PullChangesResponse {
    PullChangesResponse {
        changes: page.changes.into_iter().map(to_wire_change).collect(),
        next_cursor: page.next_cursor,
        has_more: page.has_more,
    }
}

fn to_wire_change(change: Change) -> ChangeEnvelope {
    let operation = |deleted: bool| {
        if deleted {
            ChangeOperation::Delete as i32
        } else {
            ChangeOperation::Upsert as i32
        }
    };
    let change_payload = match change.entity {
        ChangedEntity::Basket {
            id,
            version,
            snapshot,
        } => change_envelope::Change::Basket(BasketChange {
            operation: operation(snapshot.is_none()),
            snapshot: snapshot.map(to_wire_basket),
            basket_id: id.to_string(),
            version,
        }),
        ChangedEntity::Shop {
            id,
            version,
            snapshot,
        } => change_envelope::Change::Shop(ShopChange {
            operation: operation(snapshot.is_none()),
            snapshot: snapshot.map(to_wire_shop),
            shop_id: id.to_string(),
            version,
        }),
    };
    ChangeEnvelope {
        cursor: change.cursor,
        command_id: change.command_id.to_string(),
        change: Some(change_payload),
    }
}

fn to_wire_basket(snapshot: BasketSnapshot) -> WireBasketSnapshot {
    WireBasketSnapshot {
        id: snapshot.id.to_string(),
        name: snapshot.name,
        version: snapshot.version,
        items: snapshot
            .items
            .into_iter()
            .map(|item| WireBasketItemSnapshot {
                id: item.id.to_string(),
                canonical_item_id: item.canonical_item_id.to_string(),
                name: item.name,
            })
            .collect(),
        member_count: snapshot.member_count,
    }
}

fn to_wire_shop(snapshot: ShopSnapshot) -> WireShopSnapshot {
    WireShopSnapshot {
        id: snapshot.id.to_string(),
        name: snapshot.name,
        version: snapshot.version,
        ordered_canonical_item_ids: snapshot
            .ordered_item_ids
            .iter()
            .map(Uuid::to_string)
            .collect(),
        member_count: snapshot.member_count,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::api::protocol::sync::{AddBasketItem, CreateBasket};

    fn envelope(command_id: &str, command: Option<command_envelope::Command>) -> CommandEnvelope {
        CommandEnvelope {
            command_id: command_id.to_string(),
            device_id: "test-device".to_string(),
            client_timestamp_ms: 0,
            command,
        }
    }

    fn rejection_code(result: Result<(Uuid, Command), CommandOutcome>) -> RejectionCode {
        match result {
            Err(CommandOutcome::Rejected { code, .. }) => code,
            other => panic!("expected a rejection, got {other:?}"),
        }
    }

    #[test]
    fn invalid_command_id_is_rejected() {
        let create = command_envelope::Command::CreateBasket(CreateBasket {
            basket_id: Uuid::new_v4().to_string(),
            name: "Groceries".to_string(),
        });
        assert_eq!(
            rejection_code(to_domain(&envelope("not-a-uuid", Some(create)))),
            RejectionCode::InvalidCommandId
        );
    }

    #[test]
    fn missing_payload_is_rejected() {
        assert_eq!(
            rejection_code(to_domain(&envelope(&Uuid::new_v4().to_string(), None))),
            RejectionCode::MissingCommand
        );
    }

    #[test]
    fn invalid_entity_id_is_rejected() {
        let add = command_envelope::Command::AddBasketItem(AddBasketItem {
            basket_id: Uuid::new_v4().to_string(),
            basket_item_id: "nope".to_string(),
            item_name: "Milk".to_string(),
            expected_basket_version: 1,
        });
        assert_eq!(
            rejection_code(to_domain(&envelope(&Uuid::new_v4().to_string(), Some(add)))),
            RejectionCode::InvalidEntityId
        );
    }

    #[test]
    fn valid_command_is_translated() {
        let command_id = Uuid::new_v4();
        let basket_id = Uuid::new_v4();
        let create = command_envelope::Command::CreateBasket(CreateBasket {
            basket_id: basket_id.to_string(),
            name: "Groceries".to_string(),
        });
        assert_eq!(
            to_domain(&envelope(&command_id.to_string(), Some(create))),
            Ok((
                command_id,
                Command::CreateBasket {
                    basket_id,
                    name: "Groceries".to_string(),
                }
            ))
        );
    }

    #[test]
    fn rejection_is_sent_with_its_wire_code() {
        let result = to_wire_result(
            "id".to_string(),
            CommandOutcome::rejected(RejectionCode::VersionConflict, "stale"),
        );
        assert_eq!(result.status, CommandStatus::Rejected as i32);
        assert_eq!(result.rejection_code, "version_conflict");
    }
}
