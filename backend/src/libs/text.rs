/// Normalizes an item name into the form identity is keyed on: trimmed,
/// lowercased, internal whitespace collapsed. Two names that normalize to
/// the same value resolve to the same global `items` row.
pub fn canonical_name(name: &str) -> String {
    name.split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase()
}
