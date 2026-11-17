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
    api::error::{ApiError, ApiResult},
    domain::telemetry::PUSH_COMMANDS,
};
use crate::{
    api::{
        middleware::auth::AuthState,
        protocol::sync::{
            BasketChange, BasketItemSnapshot as WireBasketItemSnapshot,
            BasketSnapshot as WireBasketSnapshot, ChangeEnvelope, ChangeOperation, CommandEnvelope,
            CommandResult, CommandStatus, EntityType, LiveEntities, LiveEntity as WireLiveEntity,
            PullChangesRequest, PullChangesResponse, PushCommandsRequest, PushCommandsResponse,
            ShopChange, ShopLocation as WireShopLocation, ShopSnapshot as WireShopSnapshot,
            SyncStateResponse, change_envelope, command_envelope,
        },
    },
    domain::command::Handler,
    entities::{
        basket::BasketSnapshot,
        command::{Command, CommandOutcome, RejectionCode},
        membership::SharedEntity,
        shop::{ShopLocation, ShopSnapshot},
        sync::{Change, ChangedEntity, ChangesPage, LiveEntity},
    },
};

const MAX_COMMANDS_PER_PUSH: usize = 500;

pub async fn push(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    body: Bytes,
) -> ApiResult<impl IntoResponse> {
    let request = PushCommandsRequest::decode(body).map_err(|error| {
        tracing::debug!("Undecodable push: {error}");
        invalid_request()
    })?;
    tracing::debug!(?request, "push request");
    if request.commands.len() > MAX_COMMANDS_PER_PUSH {
        return Err(ApiError::new(
            StatusCode::PAYLOAD_TOO_LARGE,
            "too_many_commands",
        ));
    }
    PUSH_COMMANDS.record(request.commands.len() as u64, &[]);
    tracing::Span::current().record("sync.commands", request.commands.len());

    let mut results = Vec::with_capacity(request.commands.len());
    for envelope in request.commands {
        // Rejected rather than failed, so the batch continues and the client stops
        // retrying it.
        let outcome = match to_domain(&envelope) {
            Ok((command_id, command)) => {
                handler.execute(auth.user_id, command_id, &command).await?
            }
            Err(rejection) => rejection,
        };
        results.push(to_wire_result(envelope.command_id, outcome));
    }

    let response = PushCommandsResponse { results };
    tracing::debug!(?response, "push response");

    Ok(protobuf(&response))
}

pub async fn pull(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
    body: Bytes,
) -> ApiResult<impl IntoResponse> {
    let request = PullChangesRequest::decode(body).map_err(|error| {
        tracing::debug!("Undecodable pull: {error}");
        invalid_request()
    })?;
    tracing::debug!(?request, "pull request");

    let page = handler
        .pull_changes(auth.user_id, request.after_cursor, request.limit)
        .await?;
    let response = to_wire_page(page);
    tracing::debug!(?response, "pull response");
    Ok(protobuf(&response))
}

pub async fn state(
    State(handler): State<Arc<Handler>>,
    Extension(auth): Extension<AuthState>,
) -> ApiResult<impl IntoResponse> {
    let state = handler.sync_state(auth.user_id).await?;
    Ok(protobuf(&SyncStateResponse {
        baskets: state.baskets.into_iter().map(to_wire_basket).collect(),
        shops: state.shops.into_iter().map(to_wire_shop).collect(),
        cursor: state.cursor,
    }))
}

fn invalid_request() -> ApiError {
    ApiError::new(StatusCode::BAD_REQUEST, "invalid_request")
}

fn protobuf<M: Message>(message: &M) -> impl IntoResponse + use<M> {
    (
        [(header::CONTENT_TYPE, "application/x-protobuf")],
        message.encode_to_vec(),
    )
}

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
        command_envelope::Command::RenameBasket(command) => Command::RenameBasket {
            basket_id: parse_id(&command.basket_id)?,
            name: command.name.clone(),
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
        command_envelope::Command::RenameShop(command) => Command::RenameShop {
            shop_id: parse_id(&command.shop_id)?,
            name: command.name.clone(),
            expected_version: command.expected_version,
        },
        command_envelope::Command::SetShopLocation(command) => Command::SetShopLocation {
            shop_id: parse_id(&command.shop_id)?,
            location: command.location.as_ref().map(to_location).transpose()?,
            expected_version: command.expected_version,
        },
        command_envelope::Command::AddBasketItem(command) => Command::AddBasketItem {
            basket_id: parse_id(&command.basket_id)?,
            basket_item_id: parse_id(&command.basket_item_id)?,
            item_name: command.item_name.clone(),
            amount: command.amount.clone(),
            expected_basket_version: command.expected_basket_version,
        },
        command_envelope::Command::SetBasketItemAmount(command) => Command::SetBasketItemAmount {
            basket_id: parse_id(&command.basket_id)?,
            basket_item_id: parse_id(&command.basket_item_id)?,
            amount: command.amount.clone(),
            expected_basket_version: command.expected_basket_version,
        },
        command_envelope::Command::RemoveBasketItem(command) => Command::RemoveBasketItem {
            basket_id: parse_id(&command.basket_id)?,
            basket_item_id: parse_id(&command.basket_item_id)?,
            expected_basket_version: command.expected_basket_version,
        },
        command_envelope::Command::MoveBasketItem(command) => {
            let source_basket_id = parse_id(&command.source_basket_id)?;
            let target_basket_id = parse_id(&command.target_basket_id)?;
            if source_basket_id == target_basket_id {
                return Err(CommandOutcome::rejected(
                    RejectionCode::InvalidEntityId,
                    "Source and target basket are the same",
                ));
            }
            Command::MoveBasketItem {
                source_basket_id,
                basket_item_id: parse_id(&command.basket_item_id)?,
                expected_source_version: command.expected_source_version,
                target_basket_id,
                target_basket_item_id: parse_id(&command.target_basket_item_id)?,
                expected_target_version: command.expected_target_version,
            }
        }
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

fn to_location(location: &WireShopLocation) -> Result<ShopLocation, CommandOutcome> {
    let in_range = location.latitude.is_finite()
        && location.longitude.is_finite()
        && location.latitude.abs() <= 90.0
        && location.longitude.abs() <= 180.0;
    if !in_range {
        return Err(CommandOutcome::rejected(
            RejectionCode::InvalidLocation,
            "Latitude must be within ±90 and longitude within ±180",
        ));
    }
    Ok(ShopLocation {
        latitude: location.latitude,
        longitude: location.longitude,
    })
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
        live_entities: page.live_entities.map(|entities| LiveEntities {
            entities: entities.into_iter().map(to_wire_live_entity).collect(),
        }),
    }
}

fn to_wire_live_entity(live: LiveEntity) -> WireLiveEntity {
    let (entity_type, id) = match live.entity {
        SharedEntity::Basket(id) => (EntityType::Basket, id),
        SharedEntity::Shop(id) => (EntityType::Shop, id),
    };
    WireLiveEntity {
        entity_type: entity_type as i32,
        id: id.to_string(),
        version: live.version,
        member_count: live.member_count,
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
            moved_out,
        } => change_envelope::Change::Basket(BasketChange {
            operation: operation(snapshot.is_none()),
            snapshot: snapshot.map(to_wire_basket),
            basket_id: id.to_string(),
            version,
            moved_out_item_ids: moved_out.iter().map(Uuid::to_string).collect(),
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
        created_at_ms: change.created_at_ms,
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
                amount: item.amount,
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
        location: snapshot.location.map(|location| WireShopLocation {
            latitude: location.latitude,
            longitude: location.longitude,
        }),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::api::protocol::sync::{
        AddBasketItem, CreateBasket, MoveBasketItem, SetShopLocation,
    };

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
    fn out_of_range_or_non_finite_locations_are_rejected() {
        for (latitude, longitude) in [
            (90.5, 0.0),
            (0.0, -180.5),
            (f64::NAN, 0.0),
            (0.0, f64::INFINITY),
        ] {
            let set = command_envelope::Command::SetShopLocation(SetShopLocation {
                shop_id: Uuid::new_v4().to_string(),
                location: Some(WireShopLocation {
                    latitude,
                    longitude,
                }),
                expected_version: 1,
            });
            assert_eq!(
                rejection_code(to_domain(&envelope(&Uuid::new_v4().to_string(), Some(set)))),
                RejectionCode::InvalidLocation
            );
        }
    }

    #[test]
    fn a_missing_location_clears_it() {
        let clear = command_envelope::Command::SetShopLocation(SetShopLocation {
            shop_id: Uuid::new_v4().to_string(),
            location: None,
            expected_version: 1,
        });
        let (_, command) = to_domain(&envelope(&Uuid::new_v4().to_string(), Some(clear))).unwrap();
        assert!(matches!(
            command,
            Command::SetShopLocation { location: None, .. }
        ));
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
            amount: String::new(),
            expected_basket_version: 1,
        });
        assert_eq!(
            rejection_code(to_domain(&envelope(&Uuid::new_v4().to_string(), Some(add)))),
            RejectionCode::InvalidEntityId
        );
    }

    #[test]
    fn moving_within_the_same_basket_is_rejected() {
        let basket_id = Uuid::new_v4().to_string();
        let move_item = command_envelope::Command::MoveBasketItem(MoveBasketItem {
            source_basket_id: basket_id.clone(),
            basket_item_id: Uuid::new_v4().to_string(),
            expected_source_version: 1,
            target_basket_id: basket_id,
            target_basket_item_id: Uuid::new_v4().to_string(),
            expected_target_version: 1,
        });
        assert_eq!(
            rejection_code(to_domain(&envelope(
                &Uuid::new_v4().to_string(),
                Some(move_item)
            ))),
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
