/// Names with the same canonical form are the same global item.
pub fn canonical_name(name: &str) -> String {
    name.split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase()
}

pub fn normalize_email(email: &str) -> String {
    email.trim().to_lowercase()
}

/// Only a sanity check: which languages exist is up to the clients.
pub fn is_language_tag(tag: &str) -> bool {
    let mut parts = tag.split('-');
    let language = parts.next().unwrap_or_default();
    let region = parts.next();
    (2..=3).contains(&language.len())
        && language.bytes().all(|b| b.is_ascii_lowercase())
        && region.is_none_or(|r| r.len() == 2 && r.bytes().all(|b| b.is_ascii_uppercase()))
        && parts.next().is_none()
}

#[cfg(test)]
mod tests {
    use super::is_language_tag;

    #[test]
    fn accepts_plain_and_regional_language_tags() {
        for tag in ["en", "de", "gsw", "de-AT", "pt-BR"] {
            assert!(is_language_tag(tag), "{tag}");
        }
    }

    #[test]
    fn rejects_anything_else() {
        for tag in [
            "", "e", "english", "DE", "de-at", "de-AT-x", "de_AT", "<script>",
        ] {
            assert!(!is_language_tag(tag), "{tag}");
        }
    }
}
