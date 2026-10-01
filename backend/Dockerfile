FROM rust:latest AS builder

RUN apt-get update \
    && apt-get install -y --no-install-recommends protobuf-compiler \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app/backend

COPY contracts /app/contracts
COPY backend/Cargo.toml backend/Cargo.lock backend/build.rs ./
COPY backend/src ./src
COPY backend/migrations ./migrations
COPY backend/config ./config

RUN cargo build --release

FROM debian:latest

WORKDIR /app
COPY --from=builder /app/backend/target/release/seldon /app/seldon

ENV RUST_LOG=info

EXPOSE 3000

CMD ["./seldon", "--config-file", "/etc/seldon/config.yaml"]
