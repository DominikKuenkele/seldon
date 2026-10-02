use async_trait::async_trait;

use crate::entities::auth::{OidcTokens, RefreshedTokens};
use crate::entities::user::OidcProviderInfo;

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
    async fn send_email_change_code(
        &self,
        to: &str,
        code: &str,
        language: Option<&str>,
    ) -> Result<(), MailError>;
    async fn send_email_changed(&self, to: &str, language: Option<&str>) -> Result<(), MailError>;
}

#[derive(Debug)]
pub struct MailError(pub String);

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
