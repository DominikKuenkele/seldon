use async_trait::async_trait;
use lettre::{
    AsyncSmtpTransport, AsyncTransport, Message, Tokio1Executor,
    message::{Mailbox, header::ContentType},
    transport::smtp::authentication::Credentials,
};
use opentelemetry::KeyValue;

use crate::{
    config::{LegalOperator, Smtp, SmtpSecurity},
    domain::auth::{MailError, Mailer},
    domain::telemetry::MAILS_SENT,
};

mod texts;

use texts::MailTexts;

pub struct SmtpMailer {
    transport: AsyncSmtpTransport<Tokio1Executor>,
    from: Mailbox,
    texts: MailTexts,
}

impl SmtpMailer {
    pub fn new(config: &Smtp, operator: Option<&LegalOperator>) -> Result<Self, MailError> {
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
            texts: MailTexts::new(operator),
        })
    }
}

fn error(error: impl std::fmt::Display) -> MailError {
    MailError(error.to_string())
}

impl SmtpMailer {
    #[tracing::instrument(skip_all, fields(kind = kind))]
    async fn send(
        &self,
        kind: &'static str,
        to: &str,
        language: Option<&str>,
        code: Option<&str>,
    ) -> Result<(), MailError> {
        let (subject, body) = self.texts.render(kind, language, code);
        let message = Message::builder()
            .from(self.from.clone())
            .to(to.parse().map_err(error)?)
            .subject(subject)
            .header(ContentType::TEXT_PLAIN)
            .body(body)
            .map_err(error)?;
        let sent = self.transport.send(message).await.map_err(error);
        MAILS_SENT.add(
            1,
            &[
                KeyValue::new("kind", kind),
                KeyValue::new("outcome", if sent.is_ok() { "sent" } else { "failed" }),
            ],
        );
        sent.map(|_| ())
    }
}

#[async_trait]
impl Mailer for SmtpMailer {
    async fn send_signup_code(
        &self,
        to: &str,
        code: &str,
        language: Option<&str>,
    ) -> Result<(), MailError> {
        self.send("signup_code", to, language, Some(code)).await
    }

    async fn send_account_exists(&self, to: &str, language: Option<&str>) -> Result<(), MailError> {
        self.send("account_exists", to, language, None).await
    }

    async fn send_password_reset_code(
        &self,
        to: &str,
        code: &str,
        language: Option<&str>,
    ) -> Result<(), MailError> {
        self.send("access_code", to, language, Some(code)).await
    }

    async fn send_email_change_code(
        &self,
        to: &str,
        code: &str,
        language: Option<&str>,
    ) -> Result<(), MailError> {
        self.send("email_change_code", to, language, Some(code))
            .await
    }

    async fn send_email_changed(&self, to: &str, language: Option<&str>) -> Result<(), MailError> {
        self.send("email_changed", to, language, None).await
    }
}
