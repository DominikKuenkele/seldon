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
COPY --from=builder /app/backend/target/release/shopping /app/shopping

ENV RUST_LOG=info

EXPOSE 3000

CMD ["./shopping", "--config-file", "/etc/shopping/config.yaml"]
