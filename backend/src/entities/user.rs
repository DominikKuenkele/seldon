use uuid::Uuid;

use crate::entities::passkey::StoredPasskey;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UserKind {
    Anonymous,
    Direct,
    Oidc,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct SessionUser {
    pub user_id: Uuid,
    pub session_id: Uuid,
    pub kind: UserKind,
    pub is_debug: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct UserProfile {
    pub user_id: Uuid,
    pub kind: UserKind,
    pub email: Option<String>,
    pub email_verified: bool,
    pub is_debug: bool,
    pub language: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DeviceSession {
    pub id: Uuid,
    pub device_name: String,
    pub created_at_ms: i64,
    pub last_used_at_ms: i64,
}

#[derive(Debug, Clone)]
pub struct PasswordLogin {
    pub user_id: Uuid,
    pub password_hash: String,
}

#[derive(Debug, Clone)]
pub struct TotpSecret {
    pub secret: Option<Vec<u8>>,
    pub pending_secret: Option<Vec<u8>>,
}

#[derive(Debug, Clone)]
pub struct PendingRegistration {
    pub id: Uuid,
    pub user_id: Uuid,
    pub email: String,
    pub email_code_hash: String,
    pub email_confirmed: bool,
    pub password_hash: Option<String>,
    pub totp_secret: Option<Vec<u8>>,
    pub guest_user_id: Option<Uuid>,
    pub device_name: String,
    pub attempts: i32,
}

#[derive(Debug, Clone)]
pub struct NewDirectAccount {
    pub user_id: Uuid,
    pub replaces_guest: bool,
    pub email: String,
    pub password_hash: Option<String>,
    pub authenticator: Option<ConfirmedTotp>,
    pub passkey: Option<StoredPasskey>,
    pub recovery_code_hashes: Vec<String>,
    pub registration_id: Uuid,
}

#[derive(Debug, Clone)]
pub struct ConfirmedTotp {
    pub secret: Vec<u8>,
    pub step: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CredentialRemoval {
    Password,
    Authenticator,
    Passkey(Uuid),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RemovalOutcome {
    Removed,
    NotFound,
    WouldLockOut,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct WaysIn {
    pub password: bool,
    pub authenticator: bool,
    pub passkeys: usize,
}

impl WaysIn {
    /// A passkey is two factors on its own; a password needs the app beside it.
    pub fn can_sign_in(&self) -> bool {
        self.passkeys > 0 || (self.password && self.authenticator)
    }
}

#[derive(Debug, Clone)]
pub struct EmailChange {
    pub id: Uuid,
    pub user_id: Uuid,
    pub email: String,
    pub email_code_hash: String,
    pub attempts: i32,
}

#[derive(Debug, Clone)]
pub struct PasswordReset {
    pub id: Uuid,
    pub user_id: Option<Uuid>,
    pub email_code_hash: String,
    pub attempts: i32,
}

#[derive(Debug, Clone)]
pub struct LoginChallenge {
    pub id: Uuid,
    pub user_id: Uuid,
    pub guest_user_id: Option<Uuid>,
    pub device_name: String,
    pub attempts: i32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OidcClaims {
    pub issuer: String,
    pub subject: String,
    pub email: Option<String>,
    pub email_verified: bool,
}

#[derive(Debug, Clone)]
pub struct OidcIdentity {
    pub issuer: String,
    pub subject: String,
    pub user_id: Uuid,
    pub refresh_token: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct OidcProviderInfo {
    pub id: String,
    pub display_name: String,
    pub authorization_endpoint: String,
    pub client_id: String,
    pub scopes: Vec<String>,
    pub listed: bool,
}
