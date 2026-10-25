use minijinja::{
    Environment, Error, ErrorKind, Value, context, syntax::SyntaxConfig, value::Serde,
};
use pulldown_cmark::{Event, Parser, html};

use crate::{
    config::{Config, LegalOperator},
    domain::auth::{EMAIL_CODE_TTL, SESSION_IDLE_TIMEOUT},
};

pub const PRIVACY_LANGUAGES: [&str; 2] = ["de", "en"];
const PLACEHOLDER: &str = "CHANGE_ME";
const MARKDOWN_SPECIAL: &str = "\\`*_{}[]()<>#|!";

pub struct LegalDocuments {
    templates: Environment<'static>,
    facts: Value,
}

pub struct Document {
    pub title: &'static str,
    pub language: &'static str,
    pub markdown: String,
}

impl LegalDocuments {
    pub fn new(config: &Config) -> Option<Self> {
        let operator = config.legal.operator.as_ref()?;
        let mut templates = Environment::new();
        templates.set_syntax(
            SyntaxConfig::builder()
                .trim_blocks(true)
                .lstrip_blocks(true)
                .build()
                .expect("the default delimiters are valid"),
        );
        templates.set_formatter(|out, _, value| {
            out.write_str(&escape_markdown(&value.to_string()))
                .map_err(|_| Error::new(ErrorKind::WriteFailure, "writing a legal document"))
        });
        for (name, source) in [
            ("imprint.md", include_str!("templates/imprint.md")),
            ("privacy.de.md", include_str!("templates/privacy.de.md")),
            ("privacy.en.md", include_str!("templates/privacy.en.md")),
            ("record.md", include_str!("templates/record.md")),
        ] {
            templates
                .add_template(name, source)
                .expect("the bundled templates are valid");
        }
        let oidc_providers: Vec<String> = config
            .auth
            .oidc_providers
            .iter()
            .map(|provider| provider.display_name.clone())
            .collect();
        let facts = context! {
            operator => Value::from(Serde(operator)),
            oidc_providers,
            telemetry => config.tracing.otlp_endpoint.is_some(),
            session_days => SESSION_IDLE_TIMEOUT.as_secs() / (24 * 60 * 60),
            code_minutes => EMAIL_CODE_TTL.as_secs() / 60,
        };
        Some(Self { templates, facts })
    }

    pub fn imprint(&self) -> Result<Document, Error> {
        Ok(Document {
            title: "Impressum",
            language: "de",
            markdown: self.render("imprint.md")?,
        })
    }

    pub fn privacy(&self, language: &str) -> Result<Document, Error> {
        let (language, title) = match language {
            "de" => ("de", "Datenschutzerklärung"),
            _ => ("en", "Privacy policy"),
        };
        Ok(Document {
            title,
            language,
            markdown: self.render(&format!("privacy.{language}.md"))?,
        })
    }

    pub fn record(&self) -> Result<String, Error> {
        self.render("record.md")
    }

    fn render(&self, template: &str) -> Result<String, Error> {
        self.templates.get_template(template)?.render(&self.facts)
    }
}

impl Document {
    pub fn to_html(&self) -> String {
        // Raw HTML in the Markdown is shown as text, never passed through.
        let events = Parser::new(&self.markdown).map(|event| match event {
            Event::Html(html) | Event::InlineHtml(html) => Event::Text(html),
            other => other,
        });
        let mut body = String::new();
        html::push_html(&mut body, events);
        format!(
            "<!DOCTYPE html>\n<html lang=\"{language}\">\n<head>\n<meta charset=\"utf-8\">\n\
             <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n\
             <title>{title}</title>\n<style>{STYLE}</style>\n</head>\n<body>\n{body}</body>\n\
             </html>\n",
            language = self.language,
            title = self.title,
        )
    }
}

const STYLE: &str = "body { font-family: system-ui, sans-serif; line-height: 1.55; \
    max-width: 44rem; margin: 2rem auto; padding: 0 1rem; color: #1a1a1a; background: #fff; } \
    h1 { font-size: 1.6rem; } h2 { font-size: 1.2rem; margin-top: 2rem; } \
    h3 { font-size: 1rem; } @media (prefers-color-scheme: dark) { \
    body { color: #e6e6e6; background: #121212; } a { color: #8ab4f8; } }";

fn escape_markdown(text: &str) -> String {
    let mut escaped = String::with_capacity(text.len());
    for character in text.chars() {
        if MARKDOWN_SPECIAL.contains(character) {
            escaped.push('\\');
        }
        escaped.push(character);
    }
    escaped
}

pub fn check_operator(operator: &LegalOperator) -> Result<(), String> {
    let filled_in = serde_json::to_string(operator).map_err(|error| error.to_string())?;
    if filled_in.contains(PLACEHOLDER) {
        return Err(format!("legal.operator still contains {PLACEHOLDER}"));
    }
    if operator.phone.is_none() && operator.contact_form.is_none() {
        return Err("legal.operator needs a phone number or a contact form".to_string());
    }
    Ok(())
}
