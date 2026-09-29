#[allow(clippy::pedantic)]
pub mod sync {
    include!(concat!(env!("OUT_DIR"), "/shopping.sync.v1.rs"));
}
