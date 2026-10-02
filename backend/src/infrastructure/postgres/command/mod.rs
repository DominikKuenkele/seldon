use std::sync::Arc;

use async_trait::async_trait;
use sqlx::{PgPool, Postgres, Transaction, types::Json};
use tokio::sync::{Mutex, OwnedMutexGuard};
use tracing::Instrument;
use uuid::Uuid;

use crate::{
    domain::telemetry::LOCK_WAIT,
    domain::{
        command::{
            AccountRepository, BasketItemRepository, BasketRepository, ChangeLog,
            CommandRepository, CommandUnitOfWork, ItemCatalog, MemberRepository,
            OrderingRepository, ProcessedCommands, ShopRepository,
        },
        error::StorageError,
    },
    entities::sync::{Change, ChangedEntity},
    infrastructure::postgres::enums::{ChangeOperation, EntityType},
};

use change_log::SnapshotJson;

mod accounts;
mod basket_items;
mod baskets;
mod catalog;
mod change_log;
mod members;
mod ordering;
mod processed_commands;
mod shops;

const COMMAND_LOCK_KEY: i64 = 0x5348_4f50;

type SyncChangeRow = (
    i64,
    Uuid,
    EntityType,
    Uuid,
    ChangeOperation,
    i64,
    Option<Json<serde_json::Value>>,
);

pub struct PgCommandRepository {
    pool: PgPool,
    /// Queues commands before they take a connection, so waiting for the lock can't drain
    /// the pool that pulls and sign-ins need. The advisory lock still guards against any
    /// other repository on the same database.
    queue: Arc<Mutex<()>>,
}

impl PgCommandRepository {
    pub fn new(pool: PgPool) -> Self {
        Self {
            pool,
            queue: Arc::new(Mutex::new(())),
        }
    }
}

#[async_trait]
impl CommandRepository for PgCommandRepository {
    async fn begin(&self) -> Result<Box<dyn CommandUnitOfWork>, StorageError> {
        let started = std::time::Instant::now();
        let (queued, transaction) = async {
            let queued = self.queue.clone().lock_owned().await;
            let mut transaction = self.pool.begin().await?;
            sqlx::query("SELECT pg_advisory_xact_lock($1)")
                .bind(COMMAND_LOCK_KEY)
                .execute(&mut *transaction)
                .await?;
            Ok::<_, StorageError>((queued, transaction))
        }
        .instrument(tracing::info_span!("command_lock"))
        .await?;
        LOCK_WAIT.record(started.elapsed().as_secs_f64(), &[]);
        Ok(Box::new(PgCommandUnitOfWork {
            transaction,
            _queued: Some(queued),
        }))
    }

    async fn begin_read_only(&self) -> Result<Box<dyn CommandUnitOfWork>, StorageError> {
        let mut transaction = self.pool.begin().await?;
        sqlx::query("SET TRANSACTION READ ONLY")
            .execute(&mut *transaction)
            .await?;
        Ok(Box::new(PgCommandUnitOfWork {
            transaction,
            _queued: None,
        }))
    }

    #[tracing::instrument(skip_all, name = "db.commands.changes_after")]
    async fn changes_after(
        &self,
        user_id: Uuid,
        after_cursor: i64,
        limit: i64,
    ) -> Result<Vec<Change>, StorageError> {
        let rows: Vec<SyncChangeRow> = sqlx::query_as(
            "SELECT cursor, command_id, entity_type, entity_id, operation, version, snapshot \
             FROM sync_changes WHERE user_id = $1 AND cursor > $2 \
             ORDER BY cursor LIMIT $3",
        )
        .bind(user_id)
        .bind(after_cursor)
        .bind(limit)
        .fetch_all(&self.pool)
        .await?;

        let mut changes = Vec::with_capacity(rows.len());
        for (cursor, command_id, entity_type, entity_id, operation, version, snapshot) in rows {
            let snapshot: Option<SnapshotJson> = match snapshot {
                Some(Json(value)) if operation == ChangeOperation::Upsert => {
                    Some(serde_json::from_value(value)?)
                }
                _ => None,
            };
            let entity = match entity_type {
                EntityType::Basket => ChangedEntity::Basket {
                    id: entity_id,
                    version,
                    snapshot: snapshot.map(|s| s.into_basket(entity_id)),
                },
                EntityType::Shop => ChangedEntity::Shop {
                    id: entity_id,
                    version,
                    snapshot: snapshot.map(|s| s.into_shop(entity_id)),
                },
            };
            changes.push(Change {
                cursor,
                command_id,
                entity,
            });
        }
        Ok(changes)
    }
}

pub struct PgCommandUnitOfWork {
    pub(super) transaction: Transaction<'static, Postgres>,
    /// Dropped after the transaction ends, on commit or rollback alike.
    _queued: Option<OwnedMutexGuard<()>>,
}

/// Implements every repository trait itself (one impl per file), so each accessor
/// returns `self`.
#[async_trait]
impl CommandUnitOfWork for PgCommandUnitOfWork {
    fn processed_commands(&mut self) -> &mut dyn ProcessedCommands {
        self
    }

    fn members(&mut self) -> &mut dyn MemberRepository {
        self
    }

    fn accounts(&mut self) -> &mut dyn AccountRepository {
        self
    }

    fn baskets(&mut self) -> &mut dyn BasketRepository {
        self
    }

    fn basket_items(&mut self) -> &mut dyn BasketItemRepository {
        self
    }

    fn shops(&mut self) -> &mut dyn ShopRepository {
        self
    }

    fn catalog(&mut self) -> &mut dyn ItemCatalog {
        self
    }

    fn ordering(&mut self) -> &mut dyn OrderingRepository {
        self
    }

    fn change_log(&mut self) -> &mut dyn ChangeLog {
        self
    }

    #[tracing::instrument(skip_all, name = "db.commands.commit")]
    async fn commit(self: Box<Self>) -> Result<(), StorageError> {
        self.transaction.commit().await?;
        Ok(())
    }
}
