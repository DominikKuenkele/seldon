fn main() -> Result<(), Box<dyn std::error::Error>> {
    println!("cargo:rerun-if-changed=../contracts/seldon_sync.proto");

    prost_build::Config::new()
        .compile_protos(&["../contracts/seldon_sync.proto"], &["../contracts"])?;

    Ok(())
}
