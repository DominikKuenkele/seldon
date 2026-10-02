use uuid::Uuid;

use crate::entities::user::OidcClaims;

pub struct Session {
    pub token: String,
    pub user_id: Uuid,
}

pub struct OidcTokens {
    pub claims: OidcClaims,
    pub refresh_token: Option<String>,
}

pub struct RefreshedTokens {
    pub claims: Option<OidcClaims>,
    pub refresh_token: Option<String>,
}

pub struct AuthenticatorSetup {
    pub id: Uuid,
    pub secret: String,
    pub otpauth_url: String,
}

pub struct Registered {
    pub session: Session,
    pub recovery_codes: Vec<String>,
}

pub struct PasskeyOptions<T> {
    pub ceremony_id: Uuid,
    pub options: T,
}

pub struct PasskeySummary {
    pub id: Uuid,
    pub name: String,
    pub created_at_ms: i64,
    pub last_used_at_ms: Option<i64>,
}

pub struct AccountSecurity {
    pub has_password: bool,
    pub has_authenticator: bool,
    pub passkeys: Vec<PasskeySummary>,
}
