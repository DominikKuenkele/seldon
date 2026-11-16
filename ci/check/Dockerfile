# Everything `task check` needs, on top of the release build's Flutter and Android SDK.
ARG FLUTTER_IMAGE
ARG RUST_VERSION=1.98.1

FROM rust:${RUST_VERSION}-trixie AS rust

FROM ${FLUTTER_IMAGE}

ARG CARGO_DENY_VERSION=0.20.2
ARG TASK_VERSION=3.54.0

RUN apt-get update \
    && apt-get install -y --no-install-recommends gcc libc6-dev libssl-dev pkg-config protobuf-compiler \
    && rm -rf /var/lib/apt/lists/*

ENV RUSTUP_HOME=/usr/local/rustup CARGO_HOME=/usr/local/cargo
ENV PATH=/usr/local/cargo/bin:$PATH

COPY --from=rust /usr/local/rustup /usr/local/rustup
COPY --from=rust /usr/local/cargo /usr/local/cargo
COPY --from=ghcr.io/gitleaks/gitleaks:v8.30.1@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f /usr/bin/gitleaks /usr/local/bin/gitleaks
COPY --from=ghcr.io/google/osv-scanner:v2.7.1@sha256:a70ffffc2bfd33482953e5d6b64c6fcdb30239717a07b0f0d3ab2859ce3e4cde /osv-scanner /usr/local/bin/osv-scanner

RUN rustup component add rustfmt clippy \
    && curl -fsSL "https://github.com/EmbarkStudios/cargo-deny/releases/download/$CARGO_DENY_VERSION/cargo-deny-$CARGO_DENY_VERSION-x86_64-unknown-linux-musl.tar.gz" \
        | tar -xz --strip-components=1 -C /usr/local/bin "cargo-deny-$CARGO_DENY_VERSION-x86_64-unknown-linux-musl/cargo-deny" \
    && curl -fsSL -o /tmp/task.deb "https://github.com/go-task/task/releases/download/v$TASK_VERSION/task_${TASK_VERSION}_linux_amd64.deb" \
    && dpkg -i /tmp/task.deb \
    && rm /tmp/task.deb
