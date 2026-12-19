FROM rust:1.100.1-slim-trixie AS build
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential pkg-config protobuf-compiler libopus-dev \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY proto ./proto
COPY apps/engine/Cargo.toml apps/engine/Cargo.lock apps/engine/build.rs ./apps/engine/
COPY apps/engine/src ./apps/engine/src
WORKDIR /src/apps/engine
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/src/apps/engine/target \
    cargo build --release --locked \
 && install -D target/release/bolt-engine /out/bolt-engine

FROM debian:trixie-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates libopus0 \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 10001 --create-home bolt
COPY --from=build /out/bolt-engine /usr/local/bin/bolt-engine
USER bolt
ENV BOLT_ENGINE_ADDR=0.0.0.0:50051 \
    BOLT_ENGINE_DRAIN_SECONDS=25 \
    RUST_LOG=info
EXPOSE 50051
ENTRYPOINT ["/usr/local/bin/bolt-engine"]
