fn main() -> Result<(), Box<dyn std::error::Error>> {
    tonic_prost_build::configure()
        .build_client(false)
        .compile_protos(&["../../proto/bolt/v1/engine.proto"], &["../../proto"])?;
    Ok(())
}
