use std::time::Duration;

use uuid::Uuid;
use webauthn_rs::prelude::{
    AuthenticationResult, CreationChallengeResponse, CredentialID, DiscoverableKey,
    PasskeyRegistration, PublicKeyCredential, RegisterPublicKeyCredential,
    RequestChallengeResponse, WebauthnError,
};
use webauthn_rs_proto::ResidentKeyRequirement;

use super::{AuthError, Handler, MAX_CODE_ATTEMPTS, Proof};
use crate::entities::auth::{PasskeyOptions, PasskeySummary, Registered, Session};
use crate::entities::{
    passkey::{PasskeyCeremony, StoredPasskey},
    user::SessionUser,
};

pub(super) const CEREMONY_TTL: Duration = Duration::from_mins(5);
const MAX_PASSKEY_NAME_LENGTH: usize = 50;

impl Handler {
    #[tracing::instrument(skip_all, fields(user_id = %user.user_id))]
    pub async fn start_passkey_registration(
        &self,
        user: SessionUser,
        proof: Proof<'_>,
        name: &str,
    ) -> Result<PasskeyOptions<CreationChallengeResponse>, AuthError> {
        self.prove(user, proof).await?;
        let account = self
            .repository
            .profile(user.user_id)
            .await?
            .and_then(|profile| profile.email)
            .unwrap_or_default();
        let registered = self
            .repository
            .passkeys(user.user_id)
            .await?
            .into_iter()
            .map(|passkey| passkey.key.cred_id().clone())
            .collect();
        let (options, state) =
            self.discoverable_registration(user.user_id, &account, Some(registered))?;

        let ceremony_id = Uuid::new_v4();
        let name: String = name.trim().chars().take(MAX_PASSKEY_NAME_LENGTH).collect();
        self.repository
            .create_ceremony(
                ceremony_id,
                &PasskeyCeremony::Registration {
                    user_id: user.user_id,
                    name,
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

    #[tracing::instrument(skip_all, fields(user_id = %user.user_id))]
    pub async fn finish_passkey_registration(
        &self,
        user: SessionUser,
        ceremony_id: Uuid,
        credential: &RegisterPublicKeyCredential,
    ) -> Result<(), AuthError> {
        let Some(PasskeyCeremony::Registration {
            user_id,
            name,
            state,
        }) = self.repository.take_ceremony(ceremony_id).await?
        else {
            return Err(AuthError::ExpiredStep);
        };
        if user_id != user.user_id {
            return Err(AuthError::ExpiredStep);
        }
        let key = self
            .webauthn
            .finish_passkey_registration(credential, &state)
            .map_err(rejected)?;
        let added = self
            .repository
            .add_passkey(&StoredPasskey {
                id: Uuid::new_v4(),
                user_id,
                name,
                key,
                created_at_ms: 0,
                last_used_at_ms: None,
            })
            .await?;
        if !added {
            return Err(AuthError::PasskeyRejected);
        }
        Ok(())
    }

    #[tracing::instrument(skip_all, fields(%user_id))]
    pub async fn passkeys(&self, user_id: Uuid) -> Result<Vec<PasskeySummary>, AuthError> {
        Ok(self
            .repository
            .passkeys(user_id)
            .await?
            .into_iter()
            .map(|passkey| PasskeySummary {
                id: passkey.id,
                name: passkey.name,
                created_at_ms: passkey.created_at_ms,
                last_used_at_ms: passkey.last_used_at_ms,
            })
            .collect())
    }

    #[tracing::instrument(skip_all)]
    pub async fn start_registration_passkey(
        &self,
        registration_id: Uuid,
    ) -> Result<PasskeyOptions<CreationChallengeResponse>, AuthError> {
        let registration = self.confirmed_registration(registration_id).await?;
        let (options, state) =
            self.discoverable_registration(registration.user_id, &registration.email, None)?;
        let ceremony_id = Uuid::new_v4();
        self.repository
            .create_ceremony(
                ceremony_id,
                &PasskeyCeremony::SignUp {
                    registration_id,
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

    #[tracing::instrument(skip_all, fields(user_id = tracing::field::Empty))]
    pub async fn finish_registration_passkey(
        &self,
        ceremony_id: Uuid,
        credential: &RegisterPublicKeyCredential,
    ) -> Result<Registered, AuthError> {
        let Some(PasskeyCeremony::SignUp {
            registration_id,
            state,
        }) = self.repository.take_ceremony(ceremony_id).await?
        else {
            return Err(AuthError::ExpiredStep);
        };
        let registration = self.confirmed_registration(registration_id).await?;
        let key = self
            .webauthn
            .finish_passkey_registration(credential, &state)
            .map_err(rejected)?;
        let passkey = StoredPasskey {
            id: Uuid::new_v4(),
            user_id: registration.user_id,
            name: registration.device_name.clone(),
            key,
            created_at_ms: 0,
            last_used_at_ms: None,
        };
        self.create_direct_account(registration, None, Some(passkey))
            .await
    }

    fn discoverable_registration(
        &self,
        user_id: Uuid,
        account: &str,
        registered: Option<Vec<CredentialID>>,
    ) -> Result<(CreationChallengeResponse, PasskeyRegistration), AuthError> {
        let (mut options, state) = self
            .webauthn
            .start_passkey_registration(user_id, account, account, registered)
            .map_err(rejected)?;
        // Passwordless login has to find the key without being told the account.
        if let Some(selection) = options.public_key.authenticator_selection.as_mut() {
            selection.resident_key = Some(ResidentKeyRequirement::Required);
            selection.require_resident_key = true;
        }
        Ok((options, state))
    }

    #[tracing::instrument(skip_all)]
    pub async fn start_passkey_login(
        &self,
        device_name: &str,
        guest: Option<SessionUser>,
    ) -> Result<PasskeyOptions<RequestChallengeResponse>, AuthError> {
        let (mut options, state) = self
            .webauthn
            .start_discoverable_authentication()
            .map_err(rejected)?;
        // The library prepares autofill-style sign-in; ours is started by a button.
        options.mediation = None;
        let ceremony_id = Uuid::new_v4();
        self.repository
            .create_ceremony(
                ceremony_id,
                &PasskeyCeremony::Login {
                    guest_user_id: guest.map(|guest| guest.user_id),
                    device_name: device_name.to_string(),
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

    #[tracing::instrument(skip_all, fields(user_id = tracing::field::Empty))]
    pub async fn finish_passkey_login(
        &self,
        ceremony_id: Uuid,
        credential: &PublicKeyCredential,
    ) -> Result<Session, AuthError> {
        let Some(PasskeyCeremony::Login {
            guest_user_id,
            device_name,
            state,
        }) = self.repository.take_ceremony(ceremony_id).await?
        else {
            return Err(AuthError::ExpiredStep);
        };
        let (user_id, _) = self
            .webauthn
            .identify_discoverable_authentication(credential)
            .map_err(rejected)?;
        let passkeys = self.repository.passkeys(user_id).await?;
        let keys: Vec<DiscoverableKey> = passkeys.iter().map(|p| (&p.key).into()).collect();
        let result = self
            .webauthn
            .finish_discoverable_authentication(credential, state, &keys)
            .map_err(rejected)?;
        self.record_passkey_use(passkeys, &result).await?;
        self.log_into(user_id, guest_user_id, &device_name).await
    }

    #[tracing::instrument(skip_all)]
    pub async fn start_passkey_second_factor(
        &self,
        login_challenge_id: Uuid,
    ) -> Result<PasskeyOptions<RequestChallengeResponse>, AuthError> {
        let challenge = self
            .repository
            .login_challenge(login_challenge_id)
            .await?
            .filter(|challenge| challenge.attempts < MAX_CODE_ATTEMPTS)
            .ok_or(AuthError::ExpiredStep)?;
        let keys: Vec<_> = self
            .repository
            .passkeys(challenge.user_id)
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
            .map_err(rejected)?;
        let ceremony_id = Uuid::new_v4();
        self.repository
            .create_ceremony(
                ceremony_id,
                &PasskeyCeremony::SecondFactor {
                    login_challenge_id,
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

    #[tracing::instrument(skip_all, fields(user_id = tracing::field::Empty))]
    pub async fn finish_passkey_second_factor(
        &self,
        ceremony_id: Uuid,
        credential: &PublicKeyCredential,
    ) -> Result<Session, AuthError> {
        let Some(PasskeyCeremony::SecondFactor {
            login_challenge_id,
            state,
        }) = self.repository.take_ceremony(ceremony_id).await?
        else {
            return Err(AuthError::ExpiredStep);
        };
        let challenge = self
            .repository
            .login_challenge(login_challenge_id)
            .await?
            .filter(|challenge| challenge.attempts < MAX_CODE_ATTEMPTS)
            .ok_or(AuthError::ExpiredStep)?;
        let result = match self
            .webauthn
            .finish_passkey_authentication(credential, &state)
        {
            Ok(result) => result,
            Err(error) => {
                self.repository
                    .count_login_attempt(login_challenge_id)
                    .await?;
                return Err(rejected(error));
            }
        };
        let passkeys = self.repository.passkeys(challenge.user_id).await?;
        self.record_passkey_use(passkeys, &result).await?;
        self.repository
            .delete_login_challenge(login_challenge_id)
            .await?;
        self.log_into(
            challenge.user_id,
            challenge.guest_user_id,
            &challenge.device_name,
        )
        .await
    }

    pub(super) async fn record_passkey_use(
        &self,
        passkeys: Vec<StoredPasskey>,
        result: &AuthenticationResult,
    ) -> Result<(), AuthError> {
        for mut passkey in passkeys {
            if passkey.key.cred_id() == result.cred_id() {
                passkey.key.update_credential(result);
                self.repository
                    .save_passkey_use(passkey.id, &passkey.key)
                    .await?;
            }
        }
        Ok(())
    }
}

pub(super) fn rejected(error: WebauthnError) -> AuthError {
    tracing::info!("Passkey rejected: {error}");
    AuthError::PasskeyRejected
}
