use std::{
    sync::{Arc, Mutex, OnceLock, PoisonError},
    time::Duration,
};

use opentelemetry::{KeyValue, metrics::ObservableGauge};
use sqlx::PgPool;

use crate::domain::telemetry::METER;

const TABLE_STATS_INTERVAL: Duration = Duration::from_mins(5);

type TableStats = Arc<Mutex<Vec<(String, i64, i64)>>>;
type AppVersionStats = Arc<Mutex<Vec<(String, String, i64)>>>;

static GAUGES: OnceLock<Vec<ObservableGauge<u64>>> = OnceLock::new();

/// Pool saturation, table growth and which app versions are still in use. Table sizes come from Postgres's own
/// statistics, refreshed in the background, since a gauge can't query.
pub fn observe(pool: &PgPool) {
    let stats = TableStats::default();
    let app_versions = AppVersionStats::default();
    tokio::spawn(refresh_table_stats(
        pool.clone(),
        stats.clone(),
        app_versions.clone(),
    ));
    let in_use_pool = pool.clone();
    let max = u64::from(pool.options().get_max_connections());
    let rows = stats.clone();
    let gauges = vec![
        METER
            .u64_observable_gauge("seldon.db.pool.connections")
            .with_description("Database connections by state")
            .with_callback(move |observer| {
                let idle = u64::try_from(in_use_pool.num_idle()).unwrap_or(u64::MAX);
                let open = u64::from(in_use_pool.size());
                observer.observe(
                    open.saturating_sub(idle),
                    &[KeyValue::new("state", "in_use")],
                );
                observer.observe(idle, &[KeyValue::new("state", "idle")]);
                observer.observe(max, &[KeyValue::new("state", "max")]);
            })
            .build(),
        METER
            .u64_observable_gauge("seldon.db.table.rows")
            .with_description("Estimated rows per table")
            .with_callback(move |observer| {
                for (table, live_rows, _) in
                    rows.lock().unwrap_or_else(PoisonError::into_inner).iter()
                {
                    observer.observe(
                        u64::try_from(*live_rows).unwrap_or_default(),
                        &[KeyValue::new("table", table.clone())],
                    );
                }
            })
            .build(),
        METER
            .u64_observable_gauge("seldon.db.table.bytes")
            .with_unit("By")
            .with_description("Size per table, including indexes")
            .with_callback(move |observer| {
                for (table, _, bytes) in stats.lock().unwrap_or_else(PoisonError::into_inner).iter()
                {
                    observer.observe(
                        u64::try_from(*bytes).unwrap_or_default(),
                        &[KeyValue::new("table", table.clone())],
                    );
                }
            })
            .build(),
        METER
            .u64_observable_gauge("seldon.sessions.active")
            .with_description("Sessions used in the last 30 days, by app platform and version")
            .with_callback(move |observer| {
                for (platform, version, sessions) in app_versions
                    .lock()
                    .unwrap_or_else(PoisonError::into_inner)
                    .iter()
                {
                    observer.observe(
                        u64::try_from(*sessions).unwrap_or_default(),
                        &[
                            KeyValue::new("client.platform", platform.clone()),
                            KeyValue::new("client.version", version.clone()),
                        ],
                    );
                }
            })
            .build(),
    ];
    let _ = GAUGES.set(gauges);
}

async fn refresh_table_stats(pool: PgPool, stats: TableStats, app_versions: AppVersionStats) {
    let mut interval = tokio::time::interval(TABLE_STATS_INTERVAL);
    loop {
        interval.tick().await;
        let rows: Result<Vec<(String, i64, i64)>, _> = sqlx::query_as(
            "SELECT relname::TEXT, n_live_tup, pg_total_relation_size(relid) \
             FROM pg_stat_user_tables",
        )
        .fetch_all(&pool)
        .await;
        match rows {
            Ok(rows) => *stats.lock().unwrap_or_else(PoisonError::into_inner) = rows,
            Err(error) => tracing::warn!("Reading table sizes failed: {error}"),
        }
        let rows: Result<Vec<(String, String, i64)>, _> = sqlx::query_as(
            "SELECT COALESCE(client_platform::TEXT, 'unknown'), \
             COALESCE(app_version, 'unknown'), COUNT(*) \
             FROM sessions WHERE last_used_at > NOW() - INTERVAL '30 days' \
             GROUP BY 1, 2",
        )
        .fetch_all(&pool)
        .await;
        match rows {
            Ok(rows) => *app_versions.lock().unwrap_or_else(PoisonError::into_inner) = rows,
            Err(error) => tracing::warn!("Counting sessions by app version failed: {error}"),
        }
    }
}
