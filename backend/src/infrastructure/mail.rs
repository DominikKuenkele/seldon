use async_trait::async_trait;
use lettre::{
    AsyncSmtpTransport, AsyncTransport, Message, Tokio1Executor,
    message::{Mailbox, header::ContentType},
    transport::smtp::authentication::Credentials,
};
use opentelemetry::KeyValue;

use crate::{
    config::{Smtp, SmtpSecurity},
    domain::auth::{MailError, Mailer},
    domain::telemetry::MAILS_SENT,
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

impl SmtpMailer {
    #[tracing::instrument(skip_all, fields(kind = kind))]
    async fn send(
        &self,
        kind: &'static str,
        to: &str,
        (subject, body): (String, String),
    ) -> Result<(), MailError> {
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
        self.send("signup_code", to, signup_code_text(code, language))
            .await
    }

    async fn send_account_exists(&self, to: &str, language: Option<&str>) -> Result<(), MailError> {
        self.send("account_exists", to, account_exists_text(language))
            .await
    }

    async fn send_password_reset_code(
        &self,
        to: &str,
        code: &str,
        language: Option<&str>,
    ) -> Result<(), MailError> {
        self.send(
            "password_reset_code",
            to,
            password_reset_text(code, language),
        )
        .await
    }

    async fn send_email_change_code(
        &self,
        to: &str,
        code: &str,
        language: Option<&str>,
    ) -> Result<(), MailError> {
        self.send(
            "email_change_code",
            to,
            email_change_code_text(code, language),
        )
        .await
    }

    async fn send_email_changed(&self, to: &str, language: Option<&str>) -> Result<(), MailError> {
        self.send("email_changed", to, email_changed_text(language))
            .await
    }
}

fn is_german(language: Option<&str>) -> bool {
    language.and_then(|tag| tag.split('-').next()) == Some("de")
}

fn signup_code_text(code: &str, language: Option<&str>) -> (String, String) {
    if is_german(language) {
        (
            format!("Dein Bestätigungscode: {code}"),
            format!(
                "Gib diesen Code in der App ein, um dein Konto anzulegen:\n\n\
                 {code}\n\nDer Code ist 30 Minuten gültig."
            ),
        )
    } else {
        (
            format!("Your confirmation code: {code}"),
            format!(
                "Enter this code in the app to create your account:\n\n\
                 {code}\n\nThe code is valid for 30 minutes."
            ),
        )
    }
}

fn account_exists_text(language: Option<&str>) -> (String, String) {
    if is_german(language) {
        (
            "Du hast bereits ein Konto".to_string(),
            "Jemand wollte mit dieser E-Mail-Adresse ein neues Konto anlegen. Du hast bereits \
             eins: melde dich stattdessen in der App an. Warst du das nicht, kannst du diese \
             E-Mail ignorieren."
                .to_string(),
        )
    } else {
        (
            "You already have an account".to_string(),
            "Someone tried to create a new account with this email address. You already have \
             one: sign in to the app instead. If this wasn't you, you can ignore this email."
                .to_string(),
        )
    }
}

fn email_change_code_text(code: &str, language: Option<&str>) -> (String, String) {
    if is_german(language) {
        (
            format!("Code für deine neue E-Mail-Adresse: {code}"),
            format!(
                "Gib diesen Code in der App ein, um diese E-Mail-Adresse für dein Konto zu \
                 verwenden:\n\n{code}\n\nDer Code ist 30 Minuten gültig. Warst du das nicht, \
                 kannst du diese E-Mail ignorieren."
            ),
        )
    } else {
        (
            format!("Code for your new email address: {code}"),
            format!(
                "Enter this code in the app to use this email address for your account:\n\n\
                 {code}\n\nThe code is valid for 30 minutes. If this wasn't you, you can ignore \
                 this email."
            ),
        )
    }
}

fn email_changed_text(language: Option<&str>) -> (String, String) {
    if is_german(language) {
        (
            "Deine E-Mail-Adresse wurde geändert".to_string(),
            "Dein Konto verwendet ab jetzt eine andere E-Mail-Adresse, die Anmeldungen auf \
             anderen Geräten wurden beendet. Warst du das nicht, wende dich sofort an den Betreiber der App."
                .to_string(),
        )
    } else {
        (
            "Your email address was changed".to_string(),
            "Your account now uses a different email address, and your other devices were \
             signed out. If this wasn't you, contact the operator of the app right away."
                .to_string(),
        )
    }
}

fn password_reset_text(code: &str, language: Option<&str>) -> (String, String) {
    if is_german(language) {
        (
            format!("Code zum Zurücksetzen deines Passworts: {code}"),
            format!(
                "Gib diesen Code in der App ein, um dein Passwort zurückzusetzen:\n\n\
                 {code}\n\nDu brauchst außerdem deinen Authenticator oder einen \
                 Wiederherstellungscode. Der Code ist 30 Minuten gültig. Warst du das nicht, \
                 kannst du diese E-Mail ignorieren."
            ),
        )
    } else {
        (
            format!("Your password reset code: {code}"),
            format!(
                "Enter this code in the app to reset your password:\n\n\
                 {code}\n\nYou'll also need your authenticator or a recovery code. The \
                 code is valid for 30 minutes. If this wasn't you, you can ignore this email."
            ),
        )
    }
}
