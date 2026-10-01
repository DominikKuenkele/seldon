#[allow(clippy::pedantic)]
pub mod sync {
    include!(concat!(env!("OUT_DIR"), "/seldon.sync.v1.rs"));
}
