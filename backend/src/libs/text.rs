use unicode_normalization::{UnicodeNormalization, char::is_combining_mark};

/// Names with the same canonical form are the same global item.
pub fn canonical_name(name: &str) -> String {
    name.split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase()
}

pub fn search_key(name: &str) -> String {
    let mut key = String::new();
    for c in canonical_name(name)
        .nfkd()
        .filter(|&c| !is_combining_mark(c))
    {
        match c {
            'ß' => key.push_str("ss"),
            'æ' => key.push_str("ae"),
            'œ' => key.push_str("oe"),
            'ø' => key.push('o'),
            'ł' => key.push('l'),
            'đ' => key.push('d'),
            'ı' => key.push('i'),
            _ => key.push(c),
        }
    }
    key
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
    use super::{is_language_tag, search_key};

    #[test]
    fn search_key_folds_umlauts_and_sharp_s_both_ways() {
        assert_eq!(search_key("Äpfel"), search_key("apfel"));
        assert_eq!(search_key("äpfel"), search_key("Apfel"));
        assert_eq!(search_key("Grieß"), search_key("griess"));
        assert_eq!(search_key("GRIEẞ"), "griess");
    }

    #[test]
    fn search_key_folds_other_latin_diacritics() {
        for (name, key) in [
            ("Crème fraîche", "creme fraiche"),
            ("Jalapeño", "jalapeno"),
            ("Açaí", "acai"),
            ("Smørrebrød", "smorrebrod"),
            ("Œufs", "oeufs"),
            ("Kiełbasa", "kielbasa"),
        ] {
            assert_eq!(search_key(name), key, "{name}");
        }
    }

    #[test]
    fn search_key_folds_turkish_letters() {
        for (name, key) in [
            ("Çiğ köfte", "cig kofte"),
            ("Şeker", "seker"),
            ("Kırmızı biber", "kirmizi biber"),
            ("İncir", "incir"),
            ("ÜZÜM", "uzum"),
            ("Döner", "doner"),
        ] {
            assert_eq!(search_key(name), key, "{name}");
        }
    }

    #[test]
    fn search_key_collapses_case_and_whitespace() {
        assert_eq!(search_key("  Hafer   MILCH "), "hafer milch");
        assert_eq!(search_key(""), "");
        assert_eq!(search_key("   "), "");
    }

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
