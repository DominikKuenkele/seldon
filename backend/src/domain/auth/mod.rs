use std::{sync::Arc, time::Duration};

use async_trait::async_trait;
use uuid::Uuid;

use crate::{
    domain::{
        account,
        error::StorageError,
        notification::{ChangeNotifier, UserEvent},
    },
    entities::user::{
        DeviceSession, LoginChallenge, NewDirectAccount, OidcClaims, OidcIdentity,
        OidcProviderInfo, PasswordLogin, PasswordReset, PendingRegistration, SessionUser,
        TotpSecret, UserKind, UserProfile,
    },
};

mod credentials;
mod direct;
mod oidc;
mod reset;

pub use direct::{AuthenticatorSetup, Registered};
pub use oidc::OidcLogin;
pub use reset::PasswordResetCompletion;

const SESSION_IDLE_TIMEOUT: Duration = Duration::from_secs(90 * 24 * 60 * 60);
const PENDING_STEP_TTL: Duration = Duration::from_secs(10 * 60);
const EMAIL_CODE_TTL: Duration = Duration::from_secs(30 * 60);
const MAX_CODE_ATTEMPTS: i32 = 5;
const MAX_DEVICE_NAME_LENGTH: usize = 100;

#[async_trait]
pub trait UserRepository: Send + Sync {
    /// `false` if a direct account already uses the email.
    async fn create_user(
        &self,
        user_id: Uuid,
        kind: UserKind,
        email: Option<&str>,
        email_verified: bool,
    ) -> Result<bool, StorageError>;
    /// `false` if the user is no guest (anymore) or a direct account already uses the email.
    async fn upgrade_guest(
        &self,
        user_id: Uuid,
        kind: UserKind,
        email: Option<&str>,
        email_verified: bool,
    ) -> Result<bool, StorageError>;
    /// All or nothing: a half-created account could never log in but would keep
    /// its email. `false` if the email is taken or the guest is gone.
    async fn create_direct_account(&self, account: &NewDirectAccount)
    -> Result<bool, StorageError>;
    async fn direct_email_taken(&self, email: &str) -> Result<bool, StorageError>;
    async fn profile(&self, user_id: Uuid) -> Result<Option<UserProfile>, StorageError>;
    async fn set_language(&self, user_id: Uuid, language: Option<&str>)
    -> Result<(), StorageError>;
    async fn set_email(
        &self,
        user_id: Uuid,
        email: Option<&str>,
        email_verified: bool,
    ) -> Result<(), StorageError>;
    /// Together with its session, so cleanup never sees a guest without one.
    async fn create_guest(
        &self,
        user_id: Uuid,
        session_id: Uuid,
        token_hash: &[u8],
        device_name: &str,
    ) -> Result<(), StorageError>;
    async fn abandoned_guests(&self) -> Result<Vec<Uuid>, StorageError>;
}

#[async_trait]
pub trait CredentialRepository: Send + Sync {
    async fn password_login(&self, email: &str) -> Result<Option<PasswordLogin>, StorageError>;
    async fn password_hash(&self, user_id: Uuid) -> Result<Option<String>, StorageError>;
    async fn set_password(&self, user_id: Uuid, password_hash: &str) -> Result<(), StorageError>;
    async fn totp(&self, user_id: Uuid) -> Result<Option<TotpSecret>, StorageError>;
    async fn set_totp(
        &self,
        user_id: Uuid,
        secret: &[u8],
        used_step: u64,
    ) -> Result<(), StorageError>;
    async fn set_pending_totp(&self, user_id: Uuid, secret: &[u8]) -> Result<(), StorageError>;
    /// `false` if this or a later step was already used: every code works only once.
    async fn use_totp_step(&self, user_id: Uuid, step: u64) -> Result<bool, StorageError>;
    async fn replace_recovery_codes(
        &self,
        user_id: Uuid,
        code_hashes: &[String],
    ) -> Result<(), StorageError>;
    async fn use_recovery_code(&self, user_id: Uuid, code_hash: &str)
    -> Result<bool, StorageError>;
}

#[async_trait]
pub trait SessionRepository: Send + Sync {
    async fn create_session(
        &self,
        session_id: Uuid,
        token_hash: &[u8],
        user_id: Uuid,
        device_name: &str,
    ) -> Result<(), StorageError>;
    /// Also keeps the session alive: idleness is measured from the last use.
    async fn use_session(
        &self,
        token_hash: &[u8],
        idle_timeout: Duration,
    ) -> Result<Option<SessionUser>, StorageError>;
    async fn sessions(&self, user_id: Uuid) -> Result<Vec<DeviceSession>, StorageError>;
    async fn delete_session(&self, user_id: Uuid, session_id: Uuid) -> Result<bool, StorageError>;
    async fn delete_sessions_except(
        &self,
        user_id: Uuid,
        keep: Option<Uuid>,
    ) -> Result<(), StorageError>;
    async fn delete_idle_sessions(&self, idle_timeout: Duration) -> Result<(), StorageError>;
}

#[async_trait]
pub trait ChallengeRepository: Send + Sync {
    async fn create_pending_registration(
        &self,
        registration: &PendingRegistration,
        ttl: Duration,
    ) -> Result<(), StorageError>;
    async fn pending_registration(
        &self,
        id: Uuid,
    ) -> Result<Option<PendingRegistration>, StorageError>;
    async fn count_registration_attempt(&self, id: Uuid) -> Result<(), StorageError>;
    async fn confirm_registration_email(
        &self,
        id: Uuid,
        password_hash: &str,
        totp_secret: &[u8],
    ) -> Result<(), StorageError>;

    async fn create_login_challenge(
        &self,
        challenge: &LoginChallenge,
        ttl: Duration,
    ) -> Result<(), StorageError>;
    async fn login_challenge(&self, id: Uuid) -> Result<Option<LoginChallenge>, StorageError>;
    async fn count_login_attempt(&self, id: Uuid) -> Result<(), StorageError>;
    async fn delete_login_challenge(&self, id: Uuid) -> Result<(), StorageError>;

    async fn create_password_reset(
        &self,
        reset: &PasswordReset,
        ttl: Duration,
    ) -> Result<(), StorageError>;
    async fn password_reset(&self, id: Uuid) -> Result<Option<PasswordReset>, StorageError>;
    async fn count_password_reset_attempt(&self, id: Uuid) -> Result<(), StorageError>;
    async fn delete_password_reset(&self, id: Uuid) -> Result<(), StorageError>;

    async fn delete_expired(&self) -> Result<(), StorageError>;
}

#[async_trait]
pub trait OidcIdentityRepository: Send + Sync {
    async fn identity_user(
        &self,
        issuer: &str,
        subject: &str,
    ) -> Result<Option<Uuid>, StorageError>;
    async fn save_identity(&self, identity: &OidcIdentity) -> Result<(), StorageError>;
    async fn identities_due_for_check(
        &self,
        checked_before: Duration,
    ) -> Result<Vec<OidcIdentity>, StorageError>;
}

pub trait AuthRepository:
    UserRepository
    + CredentialRepository
    + SessionRepository
    + ChallengeRepository
    + OidcIdentityRepository
{
}

impl<T> AuthRepository for T where
    T: UserRepository
        + CredentialRepository
        + SessionRepository
        + ChallengeRepository
        + OidcIdentityRepository
{
}

#[async_trait]
pub trait Mailer: Send + Sync {
    async fn send_signup_code(
        &self,
        to: &str,
        code: &str,
        language: Option<&str>,
    ) -> Result<(), MailError>;
    async fn send_account_exists(&self, to: &str, language: Option<&str>) -> Result<(), MailError>;
    async fn send_password_reset_code(
        &self,
        to: &str,
        code: &str,
        language: Option<&str>,
    ) -> Result<(), MailError>;
}

#[derive(Debug)]
pub struct MailError(pub String);

pub struct OidcTokens {
    pub claims: OidcClaims,
    pub refresh_token: Option<String>,
}

pub struct RefreshedTokens {
    pub claims: Option<OidcClaims>,
    pub refresh_token: Option<String>,
}

#[derive(Debug, PartialEq, Eq)]
pub enum OidcError {
    /// The provider refused: bad code, or the user was disabled or deleted.
    Rejected,
    Unavailable,
}

#[async_trait]
pub trait OidcProvider: Send + Sync {
    fn id(&self) -> &str;
    fn issuer(&self) -> &str;
    async fn info(&self) -> Result<OidcProviderInfo, OidcError>;
    async fn redeem(
        &self,
        code: &str,
        code_verifier: &str,
        redirect_uri: &str,
    ) -> Result<OidcTokens, OidcError>;
    async fn refresh(&self, refresh_token: &str) -> Result<RefreshedTokens, OidcError>;
}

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

pub struct Session {
    pub token: String,
    pub user_id: Uuid,
}

pub struct Handler {
    repository: Arc<dyn AuthRepository>,
    mailer: Arc<dyn Mailer>,
    oidc_providers: Vec<Arc<dyn OidcProvider>>,
    accounts: Arc<account::Handler>,
    notifier: Arc<dyn ChangeNotifier>,
}

impl Handler {
    pub fn new(
        repository: Arc<dyn AuthRepository>,
        mailer: Arc<dyn Mailer>,
        oidc_providers: Vec<Arc<dyn OidcProvider>>,
        accounts: Arc<account::Handler>,
        notifier: Arc<dyn ChangeNotifier>,
    ) -> Self {
        Self {
            repository,
            mailer,
            oidc_providers,
            accounts,
            notifier,
        }
    }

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
        Ok(self
            .repository
            .use_session(&credentials::hash_token(token), SESSION_IDLE_TIMEOUT)
            .await?)
    }

    pub async fn logout(&self, user: SessionUser) -> Result<(), AuthError> {
        self.revoke_session(user.user_id, user.session_id).await?;
        Ok(())
    }

    pub async fn sessions(&self, user_id: Uuid) -> Result<Vec<DeviceSession>, AuthError> {
        Ok(self.repository.sessions(user_id).await?)
    }

    pub async fn revoke_session(&self, user_id: Uuid, session_id: Uuid) -> Result<bool, AuthError> {
        let deleted = self.repository.delete_session(user_id, session_id).await?;
        if deleted {
            self.notifier.publish(user_id, UserEvent::SessionsChanged);
        }
        Ok(deleted)
    }

    pub async fn profile(&self, user_id: Uuid) -> Result<Option<UserProfile>, AuthError> {
        Ok(self.repository.profile(user_id).await?)
    }

    /// `None` follows the device's language.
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

    pub async fn run_maintenance(&self) -> Result<(), AuthError> {
        self.repository
            .delete_idle_sessions(SESSION_IDLE_TIMEOUT)
            .await?;
        self.repository.delete_expired().await?;
        for guest_id in self.repository.abandoned_guests().await? {
            self.accounts.delete_guest(guest_id).await?;
        }
        self.check_oidc_identities().await
    }

    async fn issue_session(&self, user_id: Uuid, device_name: &str) -> Result<Session, AuthError> {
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

pub(crate) fn normalize_email(email: &str) -> String {
    email.trim().to_lowercase()
}

/// Only a sanity check: which languages exist is up to the clients.
fn is_language_tag(tag: &str) -> bool {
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
