/// Every HTTP client (OIDC, OTLP export) needs it before it's built; reqwest is
/// compiled without a default provider.
pub fn install_crypto_provider() {
    // Fails only when it's installed already.
    let _ = rustls::crypto::aws_lc_rs::default_provider().install_default();
}
