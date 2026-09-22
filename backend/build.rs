fn main() -> Result<(), Box<dyn std::error::Error>> {
    println!("cargo:rerun-if-changed=../contracts/shopping_sync.proto");

    prost_build::Config::new().compile_protos(
        &["../contracts/shopping_sync.proto"],
        &["../contracts"],
    )?;

    Ok(())
}