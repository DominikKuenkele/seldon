use minijinja::{Environment, Value, context, syntax::SyntaxConfig, value::Serde};
use serde::Serialize;

use crate::{config::LegalOperator, domain::auth::EMAIL_CODE_TTL};

const LANGUAGES: [&str; 2] = ["de", "en"];
const FALLBACK_LANGUAGE: &str = "en";

macro_rules! templates {
    ($($language:literal / $name:literal),* $(,)?) => {
        [$((
            concat!($language, "/", $name, ".txt"),
            include_str!(concat!("templates/", $language, "/", $name, ".txt")),
        )),*]
    };
}

#[derive(Serialize)]
struct Operator {
    name: String,
    email: String,
}

pub(super) struct MailTexts {
    templates: Environment<'static>,
    operator: Option<Operator>,
}

impl MailTexts {
    pub(super) fn new(operator: Option<&LegalOperator>) -> Self {
        let mut templates = Environment::new();
        templates.set_syntax(
            SyntaxConfig::builder()
                .trim_blocks(true)
                .build()
                .expect("the default delimiters are valid"),
        );
        for (name, source) in templates![
            "de" / "layout",
            "de" / "signup_code",
            "de" / "account_exists",
            "de" / "access_code",
            "de" / "email_change_code",
            "de" / "email_changed",
            "en" / "layout",
            "en" / "signup_code",
            "en" / "account_exists",
            "en" / "access_code",
            "en" / "email_change_code",
            "en" / "email_changed",
        ] {
            templates
                .add_template(name, source)
                .expect("mail templates are valid");
        }
        Self {
            templates,
            operator: operator.map(|operator| Operator {
                name: operator.name.clone(),
                email: operator.email.clone(),
            }),
        }
    }

    /// Subject and body.
    pub(super) fn render(
        &self,
        kind: &str,
        language: Option<&str>,
        code: Option<&str>,
    ) -> (String, String) {
        let language = language
            .and_then(|tag| tag.split('-').next())
            .filter(|language| LANGUAGES.contains(language))
            .unwrap_or(FALLBACK_LANGUAGE);
        let rendered = self
            .templates
            .get_template(&format!("{language}/{kind}.txt"))
            .and_then(|template| {
                template.render(context! {
                    code,
                    code_minutes => EMAIL_CODE_TTL.as_secs() / 60,
                    operator => Value::from(Serde(&self.operator)),
                })
            })
            .expect("mail templates render");
        let (subject, body) = rendered.split_once('\n').unwrap_or((&rendered, ""));
        (subject.to_string(), body.to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn operator() -> LegalOperator {
        serde_json::from_value(serde_json::json!({
            "name": "Jane Doe",
            "address": ["Street 1"],
            "email": "jane@example.com",
            "phone": "123",
            "log_retention_days": 14,
            "supervisory_authority": "Authority",
            "last_updated": "2026-10-01",
        }))
        .unwrap()
    }

    #[test]
    fn every_mail_renders_in_every_language() {
        let texts = MailTexts::new(Some(&operator()));
        for language in LANGUAGES {
            for kind in [
                "signup_code",
                "account_exists",
                "access_code",
                "email_change_code",
                "email_changed",
            ] {
                let (subject, body) = texts.render(kind, Some(language), Some("123456"));
                assert!(
                    subject.starts_with("Seldon: "),
                    "{language}/{kind}: {subject}"
                );
                assert!(
                    !body.contains("{{") && !body.contains("{%"),
                    "{language}/{kind}"
                );
                assert!(body.contains("jane@example.com"), "{language}/{kind}");
            }
        }
    }

    #[test]
    fn the_code_shows_whole_in_subject_and_body() {
        let (subject, body) =
            MailTexts::new(None).render("signup_code", Some("en"), Some("123456"));

        assert!(subject.ends_with("123456"));
        assert!(body.contains("    123456\n"));
        assert!(body.contains(&format!("{} minutes", EMAIL_CODE_TTL.as_secs() / 60)));
    }

    #[test]
    fn unknown_languages_fall_back_to_english() {
        let (subject, _) = MailTexts::new(None).render("email_changed", Some("fr-FR"), None);

        assert_eq!(subject, "Seldon: Your email address was changed");
    }

    #[test]
    fn without_an_operator_the_footer_leaves_out_the_contact() {
        let (_, body) = MailTexts::new(None).render("email_changed", Some("de"), None);

        assert!(body.contains("beim Betreiber der App"));
        assert!(!body.contains("betrieben von"));
    }
}
