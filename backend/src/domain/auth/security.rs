use uuid::Uuid;
use webauthn_rs::prelude::RequestChallengeResponse;

use super::{
    AuthError, AuthenticatorSetup, Handler, PasskeyOptions, PasskeySummary, Proof,
    credentials::{self, check_totp},
    direct::check_password_rules,
    passkey::CEREMONY_TTL,
};
use crate::entities::{
    passkey::PasskeyCeremony,
    user::{CredentialRemoval, RemovalOutcome, SessionUser, WaysIn},
};

pub struct AccountSecurity {
    pub has_password: bool,
    pub has_authenticator: bool,
    pub passkeys: Vec<PasskeySummary>,
}

impl Handler {
    pub async fn account_security(&self, user_id: Uuid) -> Result<AccountSecurity, AuthError> {
        let ways_in = self.ways_in(user_id).await?;
        Ok(AccountSecurity {
            has_password: ways_in.password,
            has_authenticator: ways_in.authenticator,
            passkeys: self.passkeys(user_id).await?,
        })
    }

    pub async fn start_reauthentication(
        &self,
        user: SessionUser,
    ) -> Result<PasskeyOptions<RequestChallengeResponse>, AuthError> {
        let keys: Vec<_> = self
            .repository
            .passkeys(user.user_id)
            .await?
            .into_iter()
            .map(|passkey| passkey.key)
            .collect();
        if keys.is_empty() {
            return Err(AuthError::NotAllowed);
        }
        let (options, state) = self
            .webauthn
            .start_passkey_authentication(&keys)
            .map_err(super::passkey::rejected)?;
        let ceremony_id = Uuid::new_v4();
        self.repository
            .create_ceremony(
                ceremony_id,
                &PasskeyCeremony::Reauthentication {
                    user_id: user.user_id,
                    state,
                },
                CEREMONY_TTL,
            )
            .await?;
        Ok(PasskeyOptions {
            ceremony_id,
            options,
        })
    }

    pub(super) async fn prove(&self, user: SessionUser, proof: Proof<'_>) -> Result<(), AuthError> {
        match proof {
            Proof::Password { password, code } => {
                self.reauthenticate(user.user_id, password, code).await
            }
            Proof::Passkey {
                ceremony_id,
                credential,
            } => {
                let Some(PasskeyCeremony::Reauthentication { user_id, state }) =
                    self.repository.take_ceremony(ceremony_id).await?
                else {
                    return Err(AuthError::ExpiredStep);
                };
                if user_id != user.user_id {
                    return Err(AuthError::ExpiredStep);
                }
                let result = self
                    .webauthn
                    .finish_passkey_authentication(credential, &state)
                    .map_err(super::passkey::rejected)?;
                let passkeys = self.repository.passkeys(user_id).await?;
                self.record_passkey_use(passkeys, &result).await
            }
        }
    }

    pub async fn set_password(
        &self,
        user: SessionUser,
        proof: Proof<'_>,
        new_password: &str,
    ) -> Result<(), AuthError> {
        check_password_rules(new_password)?;
        self.prove(user, proof).await?;
        let hash = credentials::hash_password(new_password).await?;
        self.repository.set_password(user.user_id, &hash).await?;
        self.end_other_sessions(user.user_id, Some(user.session_id))
            .await
    }

    pub async fn remove_password(
        &self,
        user: SessionUser,
        proof: Proof<'_>,
    ) -> Result<(), AuthError> {
        self.prove(user, proof).await?;
        self.remove(user, CredentialRemoval::Password).await?;
        Ok(())
    }

    pub async fn start_authenticator_setup(
        &self,
        user: SessionUser,
        proof: Proof<'_>,
    ) -> Result<AuthenticatorSetup, AuthError> {
        self.prove(user, proof).await?;
        let secret = credentials::new_totp_secret();
        self.repository
            .set_pending_totp(user.user_id, &secret)
            .await?;
        let account = self
            .repository
            .profile(user.user_id)
            .await?
            .and_then(|profile| profile.email)
            .unwrap_or_default();
        Ok(AuthenticatorSetup {
            id: user.user_id,
            secret: credentials::totp_secret_text(&secret),
            otpauth_url: credentials::totp_url(&secret, &account)?,
        })
    }

    /// Returns fresh recovery codes: the old ones may have been seen with the old app.
    pub async fn confirm_authenticator_setup(
        &self,
        user: SessionUser,
        code: &str,
    ) -> Result<Vec<String>, AuthError> {
        let pending = self
            .repository
            .totp(user.user_id)
            .await?
            .and_then(|totp| totp.pending_secret)
            .ok_or(AuthError::ExpiredStep)?;
        let step = check_totp(&pending, code).ok_or(AuthError::InvalidCode)?;
        self.repository
            .set_totp(user.user_id, &pending, step)
            .await?;
        let recovery_codes = self.replace_recovery_codes(user.user_id).await?;
        self.end_other_sessions(user.user_id, Some(user.session_id))
            .await?;
        Ok(recovery_codes)
    }

    pub async fn remove_authenticator(
        &self,
        user: SessionUser,
        proof: Proof<'_>,
    ) -> Result<(), AuthError> {
        self.prove(user, proof).await?;
        self.remove(user, CredentialRemoval::Authenticator).await?;
        Ok(())
    }

    pub async fn delete_passkey(
        &self,
        user: SessionUser,
        proof: Proof<'_>,
        passkey_id: Uuid,
    ) -> Result<bool, AuthError> {
        self.prove(user, proof).await?;
        self.remove(user, CredentialRemoval::Passkey(passkey_id))
            .await
    }

    pub(super) async fn ways_in(&self, user_id: Uuid) -> Result<WaysIn, AuthError> {
        Ok(WaysIn {
            password: self.repository.password_hash(user_id).await?.is_some(),
            authenticator: self
                .repository
                .totp(user_id)
                .await?
                .is_some_and(|totp| totp.secret.is_some()),
            passkeys: self.repository.passkeys(user_id).await?.len(),
        })
    }

    /// `false` if there was nothing to remove.
    async fn remove(
        &self,
        user: SessionUser,
        removal: CredentialRemoval,
    ) -> Result<bool, AuthError> {
        match self
            .repository
            .remove_credential(user.user_id, removal, WaysIn::can_sign_in)
            .await?
        {
            RemovalOutcome::Removed => {
                self.end_other_sessions(user.user_id, Some(user.session_id))
                    .await?;
                Ok(true)
            }
            RemovalOutcome::NotFound => Ok(false),
            RemovalOutcome::WouldLockOut => Err(AuthError::LastWayIn),
        }
    }
}
