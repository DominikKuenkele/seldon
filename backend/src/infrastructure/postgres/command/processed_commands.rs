use async_trait::async_trait;
use sqlx::types::Json;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::{
    domain::{command::ProcessedCommands, error::StorageError},
    entities::command::{CommandOutcome, RejectionCode},
};
use serde::{Deserialize, Serialize};

const OUTCOME_PENDING: i64 = 0;
const OUTCOME_ACCEPTED: i64 = 1;
const OUTCOME_REJECTED: i64 = 2;

#[async_trait]
impl ProcessedCommands for PgCommandUnitOfWork {
    #[tracing::instrument(skip_all, name = "db.processed_commands.claim")]
    async fn claim(&mut self, user_id: Uuid, command_id: Uuid) -> Result<bool, StorageError> {
        let claimed = sqlx::query(
            "INSERT INTO processed_commands (user_id, command_id, outcome) \
             VALUES ($1, $2, $3) ON CONFLICT DO NOTHING",
        )
        .bind(user_id)
        .bind(command_id)
        .bind(Json(OutcomeJson {
            status: OUTCOME_PENDING,
            ..Default::default()
        }))
        .execute(&mut *self.transaction)
        .await?;
        Ok(claimed.rows_affected() == 1)
    }

    #[tracing::instrument(skip_all, name = "db.processed_commands.outcome")]
    async fn outcome(
        &mut self,
        user_id: Uuid,
        command_id: Uuid,
    ) -> Result<CommandOutcome, StorageError> {
        let Json(stored): Json<OutcomeJson> = sqlx::query_scalar(
            "SELECT outcome FROM processed_commands WHERE user_id = $1 AND command_id = $2",
        )
        .bind(user_id)
        .bind(command_id)
        .fetch_one(&mut *self.transaction)
        .await?;
        Ok(stored.into())
    }

    #[tracing::instrument(skip_all, name = "db.processed_commands.record_outcome")]
    async fn record_outcome(
        &mut self,
        user_id: Uuid,
        command_id: Uuid,
        outcome: &CommandOutcome,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "UPDATE processed_commands SET outcome = $3 \
             WHERE user_id = $1 AND command_id = $2",
        )
        .bind(user_id)
        .bind(command_id)
        .bind(Json(OutcomeJson::from(outcome)))
        .execute(&mut *self.transaction)
        .await?;
        Ok(())
    }
}

#[derive(Debug, Default, Serialize, Deserialize)]
#[serde(default)]
struct OutcomeJson {
    status: i64,
    rejection_code: String,
    rejection_message: String,
}

impl From<&CommandOutcome> for OutcomeJson {
    fn from(outcome: &CommandOutcome) -> Self {
        match outcome {
            CommandOutcome::Accepted => Self {
                status: OUTCOME_ACCEPTED,
                ..Default::default()
            },
            CommandOutcome::Rejected { code, message } => Self {
                status: OUTCOME_REJECTED,
                rejection_code: code.as_str().to_string(),
                rejection_message: message.clone(),
            },
        }
    }
}

impl From<OutcomeJson> for CommandOutcome {
    fn from(stored: OutcomeJson) -> Self {
        if stored.status == OUTCOME_ACCEPTED {
            Self::Accepted
        } else {
            Self::Rejected {
                code: RejectionCode::parse(&stored.rejection_code),
                message: stored.rejection_message,
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::OutcomeJson;
    use crate::entities::command::{CommandOutcome, RejectionCode};

    fn decode(stored: serde_json::Value) -> CommandOutcome {
        serde_json::from_value::<OutcomeJson>(stored)
            .unwrap()
            .into()
    }

    #[test]
    fn replays_stored_rejections_with_their_code() {
        let outcome = decode(json!({
            "status": 2, "rejection_code": "version_conflict", "rejection_message": "stale"
        }));
        assert_eq!(
            outcome,
            CommandOutcome::Rejected {
                code: RejectionCode::VersionConflict,
                message: "stale".to_string()
            }
        );
    }

    #[test]
    fn a_rejection_code_this_build_does_not_know_still_replays_as_rejected() {
        let outcome = decode(json!({"status": 2, "rejection_code": "from_the_future"}));
        assert!(matches!(
            outcome,
            CommandOutcome::Rejected {
                code: RejectionCode::Unknown,
                ..
            }
        ));
    }

    #[test]
    fn accepted_outcomes_replay_as_accepted() {
        assert_eq!(decode(json!({"status": 1})), CommandOutcome::Accepted);
    }
}
