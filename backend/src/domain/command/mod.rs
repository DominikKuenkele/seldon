use std::{collections::HashSet, sync::Arc, time::Instant};

use opentelemetry::KeyValue;
use uuid::Uuid;

pub use self::repository::*;
use crate::{
    domain::{
        error::StorageError,
        notification::{ChangeNotifier, ChangeSubscription, publish_to},
        telemetry::{COMMAND_DURATION, PULL_CHANGES, PULL_DURATION},
    },
    entities::notification::UserEvent,
    entities::{
        command::{Command, CommandOutcome},
        membership::SharedEntity,
        sync::{ChangedEntity, ChangesPage, SyncState},
    },
};

mod apply;
mod repository;

pub(crate) use apply::append_for_members;
use apply::apply;

const MAX_PULL_LIMIT: u32 = 500;
pub const MAX_NAME_LENGTH: usize = 200;
pub const MAX_AMOUNT_LENGTH: usize = 20;

pub struct Handler {
    repository: Arc<dyn CommandRepository>,
    notifier: Arc<dyn ChangeNotifier>,
    decay_rate: f64,
}

impl Handler {
    pub fn new(
        repository: Arc<dyn CommandRepository>,
        notifier: Arc<dyn ChangeNotifier>,
        decay_rate: f64,
    ) -> Self {
        Self {
            repository,
            notifier,
            decay_rate,
        }
    }

    #[tracing::instrument(
        skip_all,
        fields(
            %user_id,
            %command_id,
            command = command.name(),
            outcome = tracing::field::Empty,
            notified_users = tracing::field::Empty,
            notified_devices = tracing::field::Empty,
        )
    )]
    pub async fn execute(
        &self,
        user_id: Uuid,
        command_id: Uuid,
        command: &Command,
    ) -> Result<CommandOutcome, StorageError> {
        let started = Instant::now();
        let (outcome, label) = self.execute_once(user_id, command_id, command).await?;
        tracing::Span::current().record("outcome", label);
        if let CommandOutcome::Rejected { code, message } = &outcome
            && label != "replayed"
        {
            tracing::info!(code = code.as_str(), reason = message, "command rejected");
        }
        COMMAND_DURATION.record(
            started.elapsed().as_secs_f64(),
            &[
                KeyValue::new("command", command.name()),
                KeyValue::new("outcome", label),
            ],
        );
        Ok(outcome)
    }

    async fn execute_once(
        &self,
        user_id: Uuid,
        command_id: Uuid,
        command: &Command,
    ) -> Result<(CommandOutcome, &'static str), StorageError> {
        let mut unit = self.repository.begin().await?;

        if !unit.processed_commands().claim(user_id, command_id).await? {
            let stored = unit
                .processed_commands()
                .outcome(user_id, command_id)
                .await?;
            unit.commit().await?;
            return Ok((stored, "replayed"));
        }

        let mut recipients = HashSet::new();
        let outcome = apply(
            unit.as_mut(),
            user_id,
            command_id,
            command,
            &mut recipients,
            self.decay_rate,
        )
        .await?;
        unit.processed_commands()
            .record_outcome(user_id, command_id, &outcome)
            .await?;
        unit.commit().await?;

        // Only after commit, so rolled-back work never pokes clients.
        if outcome == CommandOutcome::Accepted {
            publish_to(self.notifier.as_ref(), recipients, UserEvent::DataChanged);
        }
        let label = match &outcome {
            CommandOutcome::Accepted => "accepted",
            CommandOutcome::Rejected { code, .. } => code.as_str(),
        };
        Ok((outcome, label))
    }

    pub fn subscribe_changes(&self, user_id: Uuid) -> Box<dyn ChangeSubscription> {
        self.notifier.subscribe(user_id)
    }

    #[tracing::instrument(skip_all, fields(%user_id, changes = tracing::field::Empty))]
    pub async fn pull_changes(
        &self,
        user_id: Uuid,
        after_cursor: i64,
        limit: u32,
    ) -> Result<ChangesPage, StorageError> {
        let started = Instant::now();
        let page = self.page_after(user_id, after_cursor, limit).await?;
        tracing::Span::current().record("changes", page.changes.len());
        PULL_DURATION.record(started.elapsed().as_secs_f64(), &[]);
        PULL_CHANGES.record(page.changes.len() as u64, &[]);
        Ok(page)
    }

    async fn page_after(
        &self,
        user_id: Uuid,
        after_cursor: i64,
        limit: u32,
    ) -> Result<ChangesPage, StorageError> {
        let limit = limit.clamp(1, MAX_PULL_LIMIT);
        let mut unit = self.repository.begin_read_only().await?;
        let mut changes = unit
            .change_log()
            .changes_after(user_id, after_cursor, i64::from(limit) + 1)
            .await?;
        let limit = limit as usize;

        let has_more = changes.len() > limit;
        changes.truncate(limit);
        let next_cursor = changes.last().map_or(after_cursor, |change| change.cursor);
        let live_entities = if has_more {
            None
        } else {
            Some(unit.members().live_entities(user_id).await?)
        };
        unit.commit().await?;
        Ok(ChangesPage {
            changes,
            next_cursor,
            has_more,
            live_entities,
        })
    }

    /// The tables' current state, for a client whose replica drifted from them.
    #[tracing::instrument(skip_all, fields(%user_id))]
    pub async fn sync_state(&self, user_id: Uuid) -> Result<SyncState, StorageError> {
        let mut unit = self.repository.begin_read_only().await?;
        let mut baskets = Vec::new();
        let mut shops = Vec::new();
        for live in unit.members().live_entities(user_id).await? {
            match live.entity {
                SharedEntity::Basket(id) => {
                    if let ChangedEntity::Basket {
                        snapshot: Some(snapshot),
                        ..
                    } = unit.baskets().current_state(id).await?
                    {
                        baskets.push(snapshot);
                    }
                }
                SharedEntity::Shop(id) => {
                    if let ChangedEntity::Shop {
                        snapshot: Some(snapshot),
                        ..
                    } = unit.shops().current_state(id).await?
                    {
                        shops.push(snapshot);
                    }
                }
            }
        }
        let cursor = unit.change_log().latest_cursor(user_id).await?;
        unit.commit().await?;
        Ok(SyncState {
            baskets,
            shops,
            cursor,
        })
    }
}
