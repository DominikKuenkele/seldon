ARG RUST_VERSION=1.98.1

FROM rust:${RUST_VERSION}-trixie AS builder

RUN apt-get update \
    && apt-get install -y --no-install-recommends protobuf-compiler \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app/backend

COPY contracts /app/contracts
COPY frontend/pubspec.yaml /app/frontend/pubspec.yaml
COPY backend/Cargo.toml backend/Cargo.lock backend/build.rs ./
COPY backend/src ./src
COPY backend/migrations ./migrations
COPY backend/config ./config

ARG VERSION=""
RUN SELDON_VERSION="${VERSION}" cargo build --release --locked

FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0

# TLS to SMTP, the OIDC provider and the OTLP collector is verified against the system's
# trust store.
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --no-create-home seldon

WORKDIR /app
COPY --from=builder /app/backend/target/release/seldon /app/seldon

USER seldon
ENV RUST_LOG=info

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=10s --start-period=30s --retries=3 \
    CMD ["./seldon", "--config-file", "/etc/seldon/config.yaml", "healthcheck"]

CMD ["./seldon", "--config-file", "/etc/seldon/config.yaml"]
