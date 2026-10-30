use std::sync::LazyLock;

use opentelemetry::{
    global,
    metrics::{Counter, Histogram, Meter, UpDownCounter},
};

const SECONDS: [f64; 14] = [
    0.001, 0.0025, 0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0, 10.0, 30.0,
];

// Created on first use, which is after `main` installed the meter provider; tests get
// no-op instruments.
pub static METER: LazyLock<Meter> = LazyLock::new(|| global::meter("seldon"));

pub static HTTP_REQUEST_DURATION: LazyLock<Histogram<f64>> =
    LazyLock::new(|| duration("http.server.request.duration", "HTTP requests by route"));

pub static COMMAND_DURATION: LazyLock<Histogram<f64>> = LazyLock::new(|| {
    duration(
        "seldon.command.duration",
        "Applying one sync command, including the wait for the command lock",
    )
});

pub static PUSH_COMMANDS: LazyLock<Histogram<u64>> = LazyLock::new(|| {
    METER
        .u64_histogram("seldon.sync.push.commands")
        .with_description("Commands per push")
        .with_boundaries(vec![1.0, 2.0, 5.0, 10.0, 25.0, 50.0, 100.0, 200.0, 500.0])
        .build()
});

pub static PULL_DURATION: LazyLock<Histogram<f64>> =
    LazyLock::new(|| duration("seldon.sync.pull.duration", "Pulling one page of changes"));

pub static SOLVE_DURATION: LazyLock<Histogram<f64>> = LazyLock::new(|| {
    duration(
        "seldon.ordering.solve.duration",
        "Learning one shop's order from its history",
    )
});

pub static SOLVE_ITEMS: LazyLock<Histogram<u64>> = LazyLock::new(|| {
    METER
        .u64_histogram("seldon.ordering.solve.items")
        .with_description("Items ordered in one solve")
        .with_boundaries(vec![
            5.0, 10.0, 25.0, 50.0, 100.0, 250.0, 500.0, 1000.0, 2500.0, 5000.0,
        ])
        .build()
});

pub static HASH_DURATION: LazyLock<Histogram<f64>> =
    LazyLock::new(|| duration("seldon.auth.hash.duration", "Password hashing (argon2)"));

pub static LOCK_WAIT: LazyLock<Histogram<f64>> = LazyLock::new(|| {
    duration(
        "seldon.command.lock_wait.duration",
        "Waiting for the global command lock",
    )
});

pub static SOLVE_CONSUMPTIONS: LazyLock<Histogram<u64>> = LazyLock::new(|| {
    count(
        "seldon.ordering.solve.consumptions",
        "Purchase history a solve works through",
        &[
            10, 50, 100, 250, 500, 1000, 2500, 5000, 10_000, 25_000, 50_000,
        ],
    )
});

pub static PULL_CHANGES: LazyLock<Histogram<u64>> = LazyLock::new(|| {
    count(
        "seldon.sync.pull.changes",
        "Changes per pull; the limit means a device is far behind",
        &[0, 1, 5, 10, 25, 50, 100, 250, 500],
    )
});

pub static LIVE_CONNECTIONS: LazyLock<UpDownCounter<i64>> = LazyLock::new(|| {
    METER
        .i64_up_down_counter("seldon.sync.events.connections")
        .with_description("Open live update connections")
        .build()
});

pub static LIVE_CLOSED: LazyLock<Counter<u64>> = LazyLock::new(|| {
    counter(
        "seldon.sync.events.closed",
        "Live update connections ended, by reason",
    )
});

pub static LIVE_MISSED: LazyLock<Counter<u64>> = LazyLock::new(|| {
    counter(
        "seldon.sync.events.missed",
        "Events a slow live update subscriber missed",
    )
});

pub static CLIENT_REQUESTS: LazyLock<Counter<u64>> = LazyLock::new(|| {
    counter(
        "seldon.http.client.requests",
        "Requests by app platform and version",
    )
});

pub static MAINTENANCE_RUNS: LazyLock<Counter<u64>> =
    LazyLock::new(|| counter("seldon.maintenance.runs", "Maintenance runs by outcome"));

pub static MAINTENANCE_DELETED: LazyLock<Counter<u64>> = LazyLock::new(|| {
    counter(
        "seldon.maintenance.deleted",
        "Rows maintenance deleted, by kind",
    )
});

pub static MAILS_SENT: LazyLock<Counter<u64>> =
    LazyLock::new(|| counter("seldon.mail.sent", "Mails by kind and outcome"));

pub static OIDC_DURATION: LazyLock<Histogram<f64>> = LazyLock::new(|| {
    duration(
        "seldon.oidc.duration",
        "Calls to OIDC providers by provider, operation and outcome",
    )
});

fn counter(name: &'static str, description: &'static str) -> Counter<u64> {
    METER
        .u64_counter(name)
        .with_description(description)
        .build()
}

fn count(name: &'static str, description: &'static str, boundaries: &[u32]) -> Histogram<u64> {
    METER
        .u64_histogram(name)
        .with_description(description)
        .with_boundaries(boundaries.iter().map(|&b| f64::from(b)).collect())
        .build()
}

fn duration(name: &'static str, description: &'static str) -> Histogram<f64> {
    METER
        .f64_histogram(name)
        .with_unit("s")
        .with_description(description)
        .with_boundaries(SECONDS.to_vec())
        .build()
}
