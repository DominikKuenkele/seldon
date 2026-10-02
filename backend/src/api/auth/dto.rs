use serde::{Deserialize, Serialize};
use uuid::Uuid;
use webauthn_rs::prelude::{PublicKeyCredential, RegisterPublicKeyCredential};

use crate::{
    domain::auth::Proof,
    entities::auth::{AuthenticatorSetup, PasskeyOptions, PasskeySummary, Registered, Session},
    entities::user::{DeviceSession, OidcProviderInfo, UserKind, UserProfile},
};

#[derive(Debug, Deserialize)]
pub struct GuestRequest {
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Deserialize)]
pub struct RegisterRequest {
    pub email: String,
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Deserialize)]
pub struct ConfirmRegistrationEmailRequest {
    pub registration_id: Uuid,
    pub code: String,
    #[serde(default)]
    pub password: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct RegistrationRequest {
    pub registration_id: Uuid,
}

/// Either the password with a code, or a passkey answering `/auth/me/reauthenticate`.
#[derive(Debug, Deserialize)]
#[serde(untagged)]
pub enum ProofRequest {
    Password {
        password: String,
        code: String,
    },
    Passkey {
        ceremony_id: Uuid,
        credential: Box<PublicKeyCredential>,
    },
}

impl ProofRequest {
    pub(super) fn as_proof(&self) -> Proof<'_> {
        match self {
            Self::Password { password, code } => Proof::Password { password, code },
            Self::Passkey {
                ceremony_id,
                credential,
            } => Proof::Passkey {
                ceremony_id: *ceremony_id,
                credential,
            },
        }
    }
}

#[derive(Debug, Deserialize)]
pub struct ProvenRequest {
    pub proof: ProofRequest,
}

#[derive(Debug, Deserialize)]
pub struct DeleteAccountRequest {
    pub proof: Option<ProofRequest>,
}

#[derive(Debug, Deserialize)]
pub struct StartEmailChangeRequest {
    pub proof: ProofRequest,
    pub email: String,
}

#[derive(Debug, Serialize)]
pub struct EmailChangeStartedResponse {
    pub change_id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct ConfirmEmailChangeRequest {
    pub change_id: Uuid,
    pub code: String,
}

#[derive(Debug, Deserialize)]
pub struct SetPasswordRequest {
    pub proof: ProofRequest,
    pub new_password: String,
}

#[derive(Debug, Serialize)]
pub struct AccountSecurityResponse {
    pub has_password: bool,
    pub has_authenticator: bool,
    pub passkeys: Vec<PasskeyResponse>,
}

#[derive(Debug, Serialize)]
pub struct RegistrationStartedResponse {
    pub registration_id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct ConfirmRegistrationRequest {
    pub registration_id: Uuid,
    pub code: String,
}

#[derive(Debug, Deserialize)]
pub struct StartPasswordResetRequest {
    pub email: String,
}

#[derive(Debug, Deserialize)]
pub struct CompletePasswordResetRequest {
    pub reset_id: Uuid,
    pub email_code: String,
    pub second_factor: String,
    #[serde(default)]
    pub new_password: Option<String>,
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Serialize)]
pub struct PasswordResetStartedResponse {
    pub reset_id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct PasskeyLoginStartRequest {
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Deserialize)]
pub struct PasskeySecondFactorStartRequest {
    pub challenge_id: Uuid,
}

#[derive(Debug, Deserialize)]
pub struct PasskeyFinishRequest {
    pub ceremony_id: Uuid,
    pub credential: PublicKeyCredential,
}

#[derive(Debug, Deserialize)]
pub struct PasskeyRegistrationStartRequest {
    pub proof: ProofRequest,
    #[serde(default)]
    pub name: String,
}

#[derive(Debug, Deserialize)]
pub struct PasskeyRegistrationFinishRequest {
    pub ceremony_id: Uuid,
    pub credential: RegisterPublicKeyCredential,
}

#[derive(Debug, Serialize)]
pub struct PasskeyOptionsResponse<T> {
    pub ceremony_id: Uuid,
    pub options: T,
}

impl<T> From<PasskeyOptions<T>> for PasskeyOptionsResponse<T> {
    fn from(options: PasskeyOptions<T>) -> Self {
        Self {
            ceremony_id: options.ceremony_id,
            options: options.options,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct PasskeyResponse {
    pub id: Uuid,
    pub name: String,
    pub created_at_ms: i64,
    pub last_used_at_ms: Option<i64>,
}

impl From<PasskeySummary> for PasskeyResponse {
    fn from(passkey: PasskeySummary) -> Self {
        Self {
            id: passkey.id,
            name: passkey.name,
            created_at_ms: passkey.created_at_ms,
            last_used_at_ms: passkey.last_used_at_ms,
        }
    }
}

#[derive(Debug, Deserialize)]
pub struct LoginRequest {
    pub email: String,
    pub password: String,
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Deserialize)]
pub struct ConfirmLoginRequest {
    pub challenge_id: Uuid,
    pub code: String,
}

#[derive(Debug, Deserialize)]
pub struct OidcSessionRequest {
    pub provider: String,
    pub code: String,
    pub code_verifier: String,
    pub redirect_uri: String,
    #[serde(default)]
    pub device_name: String,
}

#[derive(Debug, Deserialize)]
pub struct SetLanguageRequest {
    pub language: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct CodeRequest {
    pub code: String,
}

#[derive(Debug, Serialize)]
pub struct SessionResponse {
    pub token: String,
    pub user_id: Uuid,
}

impl From<Session> for SessionResponse {
    fn from(session: Session) -> Self {
        Self {
            token: session.token,
            user_id: session.user_id,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct RegisteredResponse {
    pub token: String,
    pub user_id: Uuid,
    pub recovery_codes: Vec<String>,
}

#[derive(Debug, Serialize)]
pub struct AuthenticatorSetupResponse {
    pub registration_id: Uuid,
    pub secret: String,
    pub otpauth_url: String,
}

impl From<AuthenticatorSetup> for AuthenticatorSetupResponse {
    fn from(setup: AuthenticatorSetup) -> Self {
        Self {
            registration_id: setup.id,
            secret: setup.secret,
            otpauth_url: setup.otpauth_url,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct NewAuthenticatorResponse {
    pub secret: String,
    pub otpauth_url: String,
}

#[derive(Debug, Serialize)]
pub struct LoginChallengeResponse {
    pub challenge_id: Uuid,
}

#[derive(Debug, Serialize)]
pub struct RecoveryCodesResponse {
    pub recovery_codes: Vec<String>,
}

#[derive(Debug, Serialize)]
pub struct OidcProviderResponse {
    pub id: String,
    pub display_name: String,
    pub authorization_endpoint: String,
    pub client_id: String,
    pub scopes: Vec<String>,
    pub listed: bool,
}

impl From<OidcProviderInfo> for OidcProviderResponse {
    fn from(info: OidcProviderInfo) -> Self {
        Self {
            id: info.id,
            display_name: info.display_name,
            authorization_endpoint: info.authorization_endpoint,
            client_id: info.client_id,
            scopes: info.scopes,
            listed: info.listed,
        }
    }
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum UserKindResponse {
    Guest,
    Direct,
    Oidc,
}

impl From<UserKind> for UserKindResponse {
    fn from(kind: UserKind) -> Self {
        match kind {
            UserKind::Anonymous => Self::Guest,
            UserKind::Direct => Self::Direct,
            UserKind::Oidc => Self::Oidc,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct ProfileResponse {
    pub user_id: Uuid,
    pub kind: UserKindResponse,
    pub email: Option<String>,
    pub email_verified: bool,
    pub is_debug: bool,
    pub language: Option<String>,
}

impl From<UserProfile> for ProfileResponse {
    fn from(profile: UserProfile) -> Self {
        Self {
            user_id: profile.user_id,
            kind: profile.kind.into(),
            email: profile.email,
            email_verified: profile.email_verified,
            is_debug: profile.is_debug,
            language: profile.language,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct DeviceSessionResponse {
    pub id: Uuid,
    pub device_name: String,
    pub created_at_ms: i64,
    pub last_used_at_ms: i64,
    pub current: bool,
}

impl DeviceSessionResponse {
    pub(super) fn new(session: DeviceSession, current: Uuid) -> Self {
        Self {
            current: session.id == current,
            id: session.id,
            device_name: session.device_name,
            created_at_ms: session.created_at_ms,
            last_used_at_ms: session.last_used_at_ms,
        }
    }
}

impl From<Registered> for RegisteredResponse {
    fn from(registered: Registered) -> Self {
        Self {
            token: registered.session.token,
            user_id: registered.session.user_id,
            recovery_codes: registered.recovery_codes,
        }
    }
}
