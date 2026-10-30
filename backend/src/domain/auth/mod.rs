use std::{sync::Arc, time::Duration};

use opentelemetry::KeyValue;
use uuid::Uuid;
use webauthn_rs::{Webauthn, prelude::PublicKeyCredential};

use crate::{
    domain::telemetry::MAINTENANCE_DELETED,
    domain::{account, error::StorageError, notification::ChangeNotifier},
    entities::auth::Session,
    entities::client::Client,
    entities::notification::UserEvent,
    entities::user::{DeviceSession, SessionUser, UserProfile},
    libs::text::is_language_tag,
};

mod credentials;
mod deletion;
mod direct;
mod oidc;
mod passkey;
mod ports;
mod repository;
mod reset;
mod security;

pub use oidc::OidcLogin;
pub use ports::{MailError, Mailer, OidcError, OidcProvider};
pub use repository::{
    AuthRepository, ChallengeRepository, CredentialRepository, OidcIdentityRepository,
    PasskeyRepository, SessionRepository, UserRepository,
};
pub use reset::PasswordResetCompletion;

pub const SESSION_IDLE_TIMEOUT: Duration = Duration::from_hours(90 * 24);
const PENDING_STEP_TTL: Duration = Duration::from_mins(10);
pub const EMAIL_CODE_TTL: Duration = Duration::from_mins(30);
const MAX_CODE_ATTEMPTS: i32 = 5;
const MAX_DEVICE_NAME_LENGTH: usize = 100;

#[derive(Debug)]
pub enum AuthError {
    InvalidCredentials,
    InvalidEmail,
    EmailTaken,
    PasswordTooShort,
    PasswordTooLong,
    /// Unknown, expired, or out of attempts: the flow has to start over.
    ExpiredStep,
    InvalidCode,
    NotAllowed,
    UnknownProvider,
    OidcRejected,
    OidcUnavailable,
    PasskeyRejected,
    /// The account would be left without a way to sign in.
    LastWayIn,
    InvalidLanguage,
    Storage(StorageError),
    Hashing(String),
}

impl From<StorageError> for AuthError {
    fn from(error: StorageError) -> Self {
        Self::Storage(error)
    }
}

impl From<OidcError> for AuthError {
    fn from(error: OidcError) -> Self {
        match error {
            OidcError::Rejected => Self::OidcRejected,
            OidcError::Unavailable => Self::OidcUnavailable,
        }
    }
}

impl std::fmt::Display for AuthError {
    fn fmt(&self, formatter: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::Storage(error) => write!(formatter, "storage failure: {error}"),
            Self::Hashing(error) => write!(formatter, "hashing failure: {error}"),
            other => write!(formatter, "{other:?}"),
        }
    }
}

/// Confirms it's really the account's owner before a sensitive change.
pub enum Proof<'a> {
    Password {
        password: &'a str,
        code: &'a str,
    },
    Passkey {
        ceremony_id: Uuid,
        credential: &'a PublicKeyCredential,
    },
}

pub struct Handler {
    repository: Arc<dyn AuthRepository>,
    mailer: Arc<dyn Mailer>,
    oidc_providers: Vec<Arc<dyn OidcProvider>>,
    webauthn: Arc<Webauthn>,
    accounts: Arc<account::Handler>,
    notifier: Arc<dyn ChangeNotifier>,
}

impl Handler {
    pub fn new(
        repository: Arc<dyn AuthRepository>,
        mailer: Arc<dyn Mailer>,
        oidc_providers: Vec<Arc<dyn OidcProvider>>,
        webauthn: Arc<Webauthn>,
        accounts: Arc<account::Handler>,
        notifier: Arc<dyn ChangeNotifier>,
    ) -> Self {
        Self {
            repository,
            mailer,
            oidc_providers,
            webauthn,
            accounts,
            notifier,
        }
    }

    #[tracing::instrument(skip_all, fields(user_id = tracing::field::Empty))]
    pub async fn start_guest(&self, device_name: &str) -> Result<Session, AuthError> {
        let user_id = Uuid::new_v4();
        let token = credentials::new_token();
        self.repository
            .create_guest(
                user_id,
                Uuid::new_v4(),
                &credentials::hash_token(&token),
                &clean_device_name(device_name),
            )
            .await?;
        Ok(Session { token, user_id })
    }

    pub async fn verify_session(&self, token: &str) -> Result<Option<SessionUser>, AuthError> {
        self.verify_session_from(token, None).await
    }

    #[tracing::instrument(skip_all, fields(user_id = tracing::field::Empty))]
    pub async fn verify_session_from(
        &self,
        token: &str,
        client: Option<Client>,
    ) -> Result<Option<SessionUser>, AuthError> {
        let user = self
            .repository
            .use_session(
                &credentials::hash_token(token),
                SESSION_IDLE_TIMEOUT,
                client,
            )
            .await?;
        if let Some(user) = &user {
            tracing::Span::current().record("user_id", tracing::field::display(user.user_id));
        }
        Ok(user)
    }

    #[tracing::instrument(skip_all, fields(user_id = %user.user_id))]
    pub async fn logout(&self, user: SessionUser) -> Result<(), AuthError> {
        self.revoke_session(user.user_id, user.session_id).await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, fields(%user_id))]
    pub async fn sessions(&self, user_id: Uuid) -> Result<Vec<DeviceSession>, AuthError> {
        Ok(self.repository.sessions(user_id).await?)
    }

    #[tracing::instrument(skip_all, fields(%user_id))]
    pub async fn revoke_session(&self, user_id: Uuid, session_id: Uuid) -> Result<bool, AuthError> {
        let deleted = self.repository.delete_session(user_id, session_id).await?;
        if deleted {
            self.notifier.publish(user_id, UserEvent::SessionsChanged);
        }
        Ok(deleted)
    }

    #[tracing::instrument(skip_all, fields(%user_id))]
    pub async fn profile(&self, user_id: Uuid) -> Result<Option<UserProfile>, AuthError> {
        Ok(self.repository.profile(user_id).await?)
    }

    /// `None` follows the device's language.
    #[tracing::instrument(skip_all, fields(%user_id))]
    pub async fn set_language(
        &self,
        user_id: Uuid,
        language: Option<&str>,
    ) -> Result<(), AuthError> {
        if language.is_some_and(|tag| !is_language_tag(tag)) {
            return Err(AuthError::InvalidLanguage);
        }
        self.repository.set_language(user_id, language).await?;
        self.notifier.publish(user_id, UserEvent::ProfileChanged);
        Ok(())
    }

    #[tracing::instrument(
        skip_all,
        fields(
            sessions_deleted = tracing::field::Empty,
            steps_deleted = tracing::field::Empty,
            guests_deleted = tracing::field::Empty,
        )
    )]
    pub async fn run_maintenance(&self) -> Result<(), AuthError> {
        let span = tracing::Span::current();
        let sessions = self
            .repository
            .delete_idle_sessions(SESSION_IDLE_TIMEOUT)
            .await?;
        span.record("sessions_deleted", sessions);
        let steps = self.repository.delete_expired().await?;
        span.record("steps_deleted", steps);
        let guests = self.repository.abandoned_guests().await?;
        for guest_id in &guests {
            self.accounts.delete_user(*guest_id).await?;
        }
        span.record("guests_deleted", guests.len());
        for (kind, deleted) in [
            ("sessions", sessions),
            ("steps", steps),
            ("guests", guests.len() as u64),
        ] {
            MAINTENANCE_DELETED.add(deleted, &[KeyValue::new("kind", kind)]);
        }
        self.check_oidc_identities().await
    }

    async fn issue_session(&self, user_id: Uuid, device_name: &str) -> Result<Session, AuthError> {
        tracing::Span::current().record("user_id", tracing::field::display(user_id));
        let token = credentials::new_token();
        self.repository
            .create_session(
                Uuid::new_v4(),
                &credentials::hash_token(&token),
                user_id,
                &clean_device_name(device_name),
            )
            .await?;
        Ok(Session { token, user_id })
    }

    async fn end_other_sessions(&self, user_id: Uuid, keep: Option<Uuid>) -> Result<(), AuthError> {
        self.repository
            .delete_sessions_except(user_id, keep)
            .await?;
        self.notifier.publish(user_id, UserEvent::SessionsChanged);
        Ok(())
    }

    /// A guest logging into an existing account brings their data along.
    async fn log_into(
        &self,
        user_id: Uuid,
        guest_id: Option<Uuid>,
        device_name: &str,
    ) -> Result<Session, AuthError> {
        if let Some(guest_id) = guest_id.filter(|guest_id| *guest_id != user_id) {
            self.accounts.merge_guest(guest_id, user_id).await?;
        }
        self.issue_session(user_id, device_name).await
    }
}

fn clean_device_name(device_name: &str) -> String {
    device_name
        .trim()
        .chars()
        .take(MAX_DEVICE_NAME_LENGTH)
        .collect()
}
