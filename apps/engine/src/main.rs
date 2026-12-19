mod bus;
mod dsp;
mod error;
mod handlers;
mod http;
mod ids;
mod player;
mod proto;
mod registry;
mod service;

use std::net::SocketAddr;
use std::time::Duration;

use anyhow::Context;
use tokio::signal::unix::{SignalKind, signal};
use tonic::transport::Server;
use tonic_health::ServingStatus;
use tonic_health::server::HealthReporter;
use tracing_subscriber::EnvFilter;

use crate::proto::engine_service_server::EngineServiceServer;
use crate::service::Engine;

const DEFAULT_DRAIN_SECONDS: u64 = 25;

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    init_tracing();
    let addr = listen_addr()?;
    let window = drain_window()?;
    let engine = Engine::new();
    engine.spawn_stats_ticker();
    let (health, health_service) = tonic_health::server::health_reporter();
    health.set_serving::<EngineServiceServer<Engine>>().await;
    tracing::info!(%addr, drain_seconds = window.as_secs(), "bolt engine listening");
    Server::builder()
        .add_service(health_service)
        .add_service(EngineServiceServer::new(engine.clone()))
        .serve_with_shutdown(addr, drained(engine, health, window))
        .await
        .context("grpc server failed")
}

fn init_tracing() {
    tracing_subscriber::fmt()
        .with_env_filter(EnvFilter::try_from_default_env().unwrap_or_else(|_| "info".into()))
        .init();
}

fn listen_addr() -> anyhow::Result<SocketAddr> {
    std::env::var("BOLT_ENGINE_ADDR")
        .unwrap_or_else(|_| "127.0.0.1:50051".into())
        .parse()
        .context("BOLT_ENGINE_ADDR is not a socket address")
}

fn drain_window() -> anyhow::Result<Duration> {
    let seconds = match std::env::var("BOLT_ENGINE_DRAIN_SECONDS") {
        Ok(value) => value
            .parse()
            .context("BOLT_ENGINE_DRAIN_SECONDS is not a whole number")?,
        Err(_) => DEFAULT_DRAIN_SECONDS,
    };
    Ok(Duration::from_secs(seconds))
}

async fn drained(engine: Engine, health: HealthReporter, window: Duration) {
    shutdown_signal().await;
    tracing::info!(
        seconds = window.as_secs(),
        "draining: moving players to other nodes"
    );
    health
        .set_not_serving::<EngineServiceServer<Engine>>()
        .await;
    health
        .set_service_status("", ServingStatus::NotServing)
        .await;
    tokio::select! {
        _ = engine.drain(window) => {}
        _ = shutdown_signal() => tracing::warn!("second signal, skipping the rest of the drain"),
    }
}

async fn shutdown_signal() {
    let mut terminate = match signal(SignalKind::terminate()) {
        Ok(stream) => stream,
        Err(_) => return std::future::pending().await,
    };
    tokio::select! {
        _ = tokio::signal::ctrl_c() => {}
        _ = terminate.recv() => {}
    }
}
