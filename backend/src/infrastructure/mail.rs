use async_trait::async_trait;
use lettre::{
    AsyncSmtpTransport, AsyncTransport, Message, Tokio1Executor,
    message::{Mailbox, header::ContentType},
    transport::smtp::authentication::Credentials,
};

use crate::{
    config::{Smtp, SmtpSecurity},
    domain::auth::{MailError, Mailer},
};

pub struct SmtpMailer {
    transport: AsyncSmtpTransport<Tokio1Executor>,
    from: Mailbox,
}

impl SmtpMailer {
    pub fn new(config: &Smtp) -> Result<Self, MailError> {
        let builder = match config.security {
            SmtpSecurity::None => {
                AsyncSmtpTransport::<Tokio1Executor>::builder_dangerous(&config.host)
            }
            SmtpSecurity::StartTls => {
                AsyncSmtpTransport::<Tokio1Executor>::starttls_relay(&config.host).map_err(error)?
            }
            SmtpSecurity::Tls => {
                AsyncSmtpTransport::<Tokio1Executor>::relay(&config.host).map_err(error)?
            }
        };
        let builder = builder.port(config.port);
        let builder = match (&config.username, &config.password) {
            (Some(username), Some(password)) => {
                builder.credentials(Credentials::new(username.clone(), password.clone()))
            }
            _ => builder,
        };
        Ok(Self {
            transport: builder.build(),
            from: config.from.parse().map_err(error)?,
        })
    }
}

fn error(error: impl std::fmt::Display) -> MailError {
    MailError(error.to_string())
}

#[async_trait]
impl Mailer for SmtpMailer {
    async fn send_verification_code(
        &self,
        to: &str,
        code: &str,
        language: Option<&str>,
    ) -> Result<(), MailError> {
        let (subject, body) = verification_text(code, language);
        let message = Message::builder()
            .from(self.from.clone())
            .to(to.parse().map_err(error)?)
            .subject(subject)
            .header(ContentType::TEXT_PLAIN)
            .body(body)
            .map_err(error)?;
        self.transport.send(message).await.map_err(error)?;
        Ok(())
    }
}

fn verification_text(code: &str, language: Option<&str>) -> (String, String) {
    match language.and_then(|tag| tag.split('-').next()) {
        Some("de") => (
            format!("Dein Bestätigungscode: {code}"),
            format!(
                "Gib diesen Code in der App ein, um deine E-Mail-Adresse zu bestätigen:\n\n\
                 {code}\n\nDer Code ist 30 Minuten gültig."
            ),
        ),
        _ => (
            format!("Your confirmation code: {code}"),
            format!(
                "Enter this code in the app to confirm your email address:\n\n\
                 {code}\n\nThe code is valid for 30 minutes."
            ),
        ),
    }
}
