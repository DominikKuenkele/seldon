FROM rust:latest AS builder

WORKDIR /app

COPY Cargo.toml Cargo.lock ./
COPY src ./src
COPY config ./config

RUN cargo build --release

FROM debian:latest

WORKDIR /app
COPY --from=builder /app/target/release/shopping /app/shopping
COPY config ./config

ENV RUST_LOG=info

EXPOSE 3000

CMD ["./shopping", "--config-file", "config/prod.yaml"]
