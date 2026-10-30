use std::time::Duration;

use async_trait::async_trait;
use uuid::Uuid;
use webauthn_rs::prelude::Passkey;

use crate::{
    domain::error::StorageError,
    entities::client::Client,
    entities::passkey::{PasskeyCeremony, StoredPasskey},
    entities::user::{
        CredentialRemoval, DeviceSession, EmailChange, LoginChallenge, NewDirectAccount,
        OidcIdentity, PasswordLogin, PasswordReset, PendingRegistration, RemovalOutcome,
        SessionUser, TotpSecret, UserKind, UserProfile, WaysIn,
    },
};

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
    async fn direct_user_id(&self, email: &str) -> Result<Option<Uuid>, StorageError>;
    async fn verified_email_in_use(&self, email: &str) -> Result<bool, StorageError>;
    async fn profile(&self, user_id: Uuid) -> Result<Option<UserProfile>, StorageError>;
    async fn set_language(&self, user_id: Uuid, language: Option<&str>)
    -> Result<(), StorageError>;
    async fn set_email(
        &self,
        user_id: Uuid,
        email: Option<&str>,
        email_verified: bool,
    ) -> Result<(), StorageError>;
    async fn change_direct_email(&self, user_id: Uuid, email: &str) -> Result<bool, StorageError>;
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
    /// Checks `still_allowed` against what would remain and removes in one step,
    /// so two removals at once can't together leave the account locked out.
    async fn remove_credential(
        &self,
        user_id: Uuid,
        removal: CredentialRemoval,
        still_allowed: for<'a> fn(&'a WaysIn) -> bool,
    ) -> Result<RemovalOutcome, StorageError>;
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
        client: Option<Client>,
    ) -> Result<Option<SessionUser>, StorageError>;
    async fn sessions(&self, user_id: Uuid) -> Result<Vec<DeviceSession>, StorageError>;
    async fn delete_session(&self, user_id: Uuid, session_id: Uuid) -> Result<bool, StorageError>;
    async fn delete_sessions_except(
        &self,
        user_id: Uuid,
        keep: Option<Uuid>,
    ) -> Result<(), StorageError>;
    async fn delete_idle_sessions(&self, idle_timeout: Duration) -> Result<u64, StorageError>;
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
        password_hash: Option<&str>,
    ) -> Result<(), StorageError>;
    async fn set_registration_totp(&self, id: Uuid, secret: &[u8]) -> Result<(), StorageError>;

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

    async fn create_email_change(
        &self,
        change: &EmailChange,
        ttl: Duration,
    ) -> Result<(), StorageError>;
    async fn email_change(&self, id: Uuid) -> Result<Option<EmailChange>, StorageError>;
    async fn count_email_change_attempt(&self, id: Uuid) -> Result<(), StorageError>;
    async fn delete_email_change(&self, id: Uuid) -> Result<(), StorageError>;

    async fn delete_expired(&self) -> Result<u64, StorageError>;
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

#[async_trait]
pub trait PasskeyRepository: Send + Sync {
    /// `false` if the credential is already registered.
    async fn add_passkey(&self, passkey: &StoredPasskey) -> Result<bool, StorageError>;
    async fn passkeys(&self, user_id: Uuid) -> Result<Vec<StoredPasskey>, StorageError>;
    async fn save_passkey_use(&self, id: Uuid, key: &Passkey) -> Result<(), StorageError>;
    async fn create_ceremony(
        &self,
        id: Uuid,
        ceremony: &PasskeyCeremony,
        ttl: Duration,
    ) -> Result<(), StorageError>;
    /// Removes it too: a ceremony answers exactly one challenge.
    async fn take_ceremony(&self, id: Uuid) -> Result<Option<PasskeyCeremony>, StorageError>;
}

pub trait AuthRepository:
    UserRepository
    + CredentialRepository
    + SessionRepository
    + ChallengeRepository
    + OidcIdentityRepository
    + PasskeyRepository
{
}

impl<T> AuthRepository for T where
    T: UserRepository
        + CredentialRepository
        + SessionRepository
        + ChallengeRepository
        + OidcIdentityRepository
        + PasskeyRepository
{
}
