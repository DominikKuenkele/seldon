fn main() -> Result<(), Box<dyn std::error::Error>> {
    println!("cargo:rerun-if-changed=../contracts/seldon_sync.proto");
    println!("cargo:rerun-if-changed=../frontend/pubspec.yaml");

    prost_build::Config::new()
        .compile_protos(&["../contracts/seldon_sync.proto"], &["../contracts"])?;

    let pubspec = std::fs::read_to_string("../frontend/pubspec.yaml")?;
    let version = pubspec
        .lines()
        .find_map(|line| line.strip_prefix("version:"))
        .ok_or("frontend/pubspec.yaml has no version")?
        .trim();
    println!("cargo:rustc-env=SELDON_APP_VERSION={version}");

    Ok(())
}
