use std::sync::LazyLock;

use opentelemetry::{
    global,
    metrics::{Histogram, Meter},
};

const SECONDS: [f64; 14] = [
    0.001, 0.0025, 0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0, 10.0, 30.0,
];

// Created on first use, which is after `main` installed the meter provider; tests get
// no-op instruments.
static METER: LazyLock<Meter> = LazyLock::new(|| global::meter("shopping"));

pub static HTTP_REQUEST_DURATION: LazyLock<Histogram<f64>> =
    LazyLock::new(|| duration("http.server.request.duration", "HTTP requests by route"));

pub static COMMAND_DURATION: LazyLock<Histogram<f64>> = LazyLock::new(|| {
    duration(
        "shopping.command.duration",
        "Applying one sync command, including the wait for the command lock",
    )
});

pub static PUSH_COMMANDS: LazyLock<Histogram<u64>> = LazyLock::new(|| {
    METER
        .u64_histogram("shopping.sync.push.commands")
        .with_description("Commands per push")
        .with_boundaries(vec![1.0, 2.0, 5.0, 10.0, 25.0, 50.0, 100.0, 200.0, 500.0])
        .build()
});

pub static PULL_DURATION: LazyLock<Histogram<f64>> =
    LazyLock::new(|| duration("shopping.sync.pull.duration", "Pulling one page of changes"));

pub static SOLVE_DURATION: LazyLock<Histogram<f64>> = LazyLock::new(|| {
    duration(
        "shopping.ordering.solve.duration",
        "Learning one shop's order from its history",
    )
});

pub static SOLVE_ITEMS: LazyLock<Histogram<u64>> = LazyLock::new(|| {
    METER
        .u64_histogram("shopping.ordering.solve.items")
        .with_description("Items ordered in one solve")
        .with_boundaries(vec![
            5.0, 10.0, 25.0, 50.0, 100.0, 250.0, 500.0, 1000.0, 2500.0, 5000.0,
        ])
        .build()
});

pub static HASH_DURATION: LazyLock<Histogram<f64>> =
    LazyLock::new(|| duration("shopping.auth.hash.duration", "Password hashing (argon2)"));

fn duration(name: &'static str, description: &'static str) -> Histogram<f64> {
    METER
        .f64_histogram(name)
        .with_unit("s")
        .with_description(description)
        .with_boundaries(SECONDS.to_vec())
        .build()
}
