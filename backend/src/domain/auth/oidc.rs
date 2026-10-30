use std::time::Duration;

use uuid::Uuid;

use super::{AuthError, Handler, OidcError, OidcProvider};
use crate::entities::auth::Session;
use crate::entities::user::{OidcIdentity, OidcProviderInfo, SessionUser, UserKind};

const IDENTITY_CHECK_INTERVAL: Duration = Duration::from_hours(24);

pub struct OidcLogin<'a> {
    pub provider_id: &'a str,
    pub code: &'a str,
    pub code_verifier: &'a str,
    pub redirect_uri: &'a str,
    pub device_name: &'a str,
}

impl Handler {
    #[tracing::instrument(skip_all)]
    pub async fn oidc_providers(&self) -> Vec<OidcProviderInfo> {
        let mut providers = Vec::new();
        for provider in &self.oidc_providers {
            match provider.info().await {
                Ok(info) => providers.push(info),
                Err(error) => {
                    tracing::warn!(
                        provider = provider.id(),
                        "OIDC provider unavailable: {error:?}"
                    );
                }
            }
        }
        providers
    }

    #[tracing::instrument(skip_all, fields(provider = login.provider_id, user_id = tracing::field::Empty))]
    pub async fn oidc_login(
        &self,
        login: OidcLogin<'_>,
        guest: Option<SessionUser>,
    ) -> Result<Session, AuthError> {
        let provider = self
            .oidc_providers
            .iter()
            .find(|provider| provider.id() == login.provider_id)
            .ok_or(AuthError::UnknownProvider)?;
        let tokens = provider
            .redeem(login.code, login.code_verifier, login.redirect_uri)
            .await?;
        let claims = tokens.claims;
        let email = claims.email.as_deref();

        let existing = self
            .repository
            .identity_user(&claims.issuer, &claims.subject)
            .await?;
        let guest_id = guest.map(|guest| guest.user_id);
        let user_id = match existing {
            Some(user_id) => {
                self.repository
                    .set_email(user_id, email, claims.email_verified)
                    .await?;
                user_id
            }
            None => {
                if claims.email_verified
                    && let Some(email) = email
                    && self.repository.verified_email_in_use(email).await?
                {
                    return Err(AuthError::EmailTaken);
                }
                let upgraded_guest = match guest_id {
                    Some(guest_id) => self
                        .repository
                        .upgrade_guest(guest_id, UserKind::Oidc, email, claims.email_verified)
                        .await?
                        .then_some(guest_id),
                    None => None,
                };
                match upgraded_guest {
                    Some(guest_id) => {
                        self.end_other_sessions(guest_id, None).await?;
                        guest_id
                    }
                    None => {
                        let user_id = Uuid::new_v4();
                        self.repository
                            .create_user(user_id, UserKind::Oidc, email, claims.email_verified)
                            .await?;
                        user_id
                    }
                }
            }
        };
        self.repository
            .save_identity(&OidcIdentity {
                issuer: claims.issuer,
                subject: claims.subject,
                user_id,
                refresh_token: tokens.refresh_token,
            })
            .await?;
        self.log_into(user_id, guest_id, login.device_name).await
    }

    pub(super) async fn check_oidc_identities(&self) -> Result<(), AuthError> {
        let due = self
            .repository
            .identities_due_for_check(IDENTITY_CHECK_INTERVAL)
            .await?;
        for identity in due {
            let Some(provider) = self.provider_for(&identity.issuer) else {
                continue;
            };
            let Some(refresh_token) = identity.refresh_token.as_deref() else {
                tracing::info!(user_id = %identity.user_id, "OIDC login can't be checked, ending sessions");
                self.end_unverified_identity(identity).await?;
                continue;
            };
            match provider.refresh(refresh_token).await {
                Ok(refreshed) => {
                    if let Some(claims) = &refreshed.claims {
                        self.repository
                            .set_email(
                                identity.user_id,
                                claims.email.as_deref(),
                                claims.email_verified,
                            )
                            .await?;
                    }
                    self.repository
                        .save_identity(&OidcIdentity {
                            refresh_token: refreshed
                                .refresh_token
                                .or(identity.refresh_token.clone()),
                            ..identity
                        })
                        .await?;
                }
                Err(OidcError::Rejected) => {
                    tracing::info!(user_id = %identity.user_id, "OIDC provider revoked the login, ending sessions");
                    self.end_unverified_identity(identity).await?;
                }
                Err(OidcError::Unavailable) => {}
            }
        }
        Ok(())
    }

    async fn end_unverified_identity(&self, identity: OidcIdentity) -> Result<(), AuthError> {
        self.end_other_sessions(identity.user_id, None).await?;
        self.repository
            .save_identity(&OidcIdentity {
                refresh_token: None,
                ..identity
            })
            .await?;
        Ok(())
    }

    fn provider_for(&self, issuer: &str) -> Option<&dyn OidcProvider> {
        self.oidc_providers
            .iter()
            .find(|provider| {
                provider.issuer().trim_end_matches('/') == issuer.trim_end_matches('/')
            })
            .map(AsRef::as_ref)
    }
}
