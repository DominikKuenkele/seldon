use uuid::Uuid;

use super::{
    AuthError, EMAIL_CODE_TTL, Handler, MAX_CODE_ATTEMPTS, PENDING_STEP_TTL, Session,
    credentials::{self, check_totp},
    normalize_email,
};
use crate::entities::{
    passkey::StoredPasskey,
    user::{ConfirmedTotp, LoginChallenge, NewDirectAccount, PendingRegistration, SessionUser},
};

const MIN_PASSWORD_LENGTH: usize = 10;
const MAX_PASSWORD_LENGTH: usize = 256;

pub struct AuthenticatorSetup {
    pub id: Uuid,
    pub secret: String,
    pub otpauth_url: String,
}

pub struct Registered {
    pub session: Session,
    pub recovery_codes: Vec<String>,
}

impl Handler {
    #[tracing::instrument(skip_all)]
    pub async fn start_registration(
        &self,
        email: &str,
        device_name: &str,
        guest: Option<SessionUser>,
        device_language: Option<&str>,
    ) -> Result<Uuid, AuthError> {
        let email = normalize_email(email);
        if !is_plausible_email(&email) {
            return Err(AuthError::InvalidEmail);
        }
        let code = credentials::new_numeric_code();
        let registration = PendingRegistration {
            id: Uuid::new_v4(),
            user_id: guest.map_or_else(Uuid::new_v4, |guest| guest.user_id),
            email_code_hash: credentials::hash_code(&code),
            email_confirmed: false,
            password_hash: None,
            totp_secret: None,
            guest_user_id: guest.map(|guest| guest.user_id),
            device_name: device_name.to_string(),
            attempts: 0,
            email,
        };
        self.repository
            .create_pending_registration(&registration, EMAIL_CODE_TTL)
            .await?;
        let sent = if self
            .repository
            .direct_user_id(&registration.email)
            .await?
            .is_some()
        {
            self.mailer
                .send_account_exists(&registration.email, device_language)
                .await
        } else {
            self.mailer
                .send_signup_code(&registration.email, &code, device_language)
                .await
        };
        if let Err(error) = sent {
            tracing::error!("Sending the sign-up email failed: {error:?}");
        }
        Ok(registration.id)
    }

    /// A password is optional: without one, the account signs in with passkeys only.
    #[tracing::instrument(skip_all)]
    pub async fn confirm_registration_email(
        &self,
        registration_id: Uuid,
        code: &str,
        password: Option<&str>,
    ) -> Result<(), AuthError> {
        if let Some(password) = password {
            check_password_rules(password)?;
        }
        let registration = self.open_registration(registration_id).await?;
        if registration.email_code_hash != credentials::hash_code(code.trim()) {
            self.repository
                .count_registration_attempt(registration_id)
                .await?;
            return Err(AuthError::InvalidCode);
        }
        let password_hash = match password {
            Some(password) => Some(credentials::hash_password(password).await?),
            None => None,
        };
        self.repository
            .confirm_registration_email(registration_id, password_hash.as_deref())
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all)]
    pub async fn start_registration_authenticator(
        &self,
        registration_id: Uuid,
    ) -> Result<AuthenticatorSetup, AuthError> {
        let registration = self.confirmed_registration(registration_id).await?;
        if registration.password_hash.is_none() {
            return Err(AuthError::NotAllowed);
        }
        let secret = credentials::new_totp_secret();
        self.repository
            .set_registration_totp(registration_id, &secret)
            .await?;
        Ok(AuthenticatorSetup {
            id: registration_id,
            secret: credentials::totp_secret_text(&secret),
            otpauth_url: credentials::totp_url(&secret, &registration.email)?,
        })
    }

    #[tracing::instrument(skip_all)]
    pub async fn confirm_registration(
        &self,
        registration_id: Uuid,
        code: &str,
    ) -> Result<Registered, AuthError> {
        let registration = self.confirmed_registration(registration_id).await?;
        let (Some(_), Some(totp_secret)) = (
            registration.password_hash.as_ref(),
            registration.totp_secret.as_ref(),
        ) else {
            return Err(AuthError::ExpiredStep);
        };
        let Some(step) = check_totp(totp_secret, code) else {
            self.repository
                .count_registration_attempt(registration_id)
                .await?;
            return Err(AuthError::InvalidCode);
        };
        let authenticator = ConfirmedTotp {
            secret: totp_secret.clone(),
            step,
        };
        self.create_direct_account(registration, Some(authenticator), None)
            .await
    }

    pub(super) async fn create_direct_account(
        &self,
        registration: PendingRegistration,
        authenticator: Option<ConfirmedTotp>,
        passkey: Option<StoredPasskey>,
    ) -> Result<Registered, AuthError> {
        let (recovery_codes, recovery_code_hashes) = new_recovery_codes();
        let created = self
            .repository
            .create_direct_account(&NewDirectAccount {
                user_id: registration.user_id,
                replaces_guest: registration.guest_user_id.is_some(),
                email: registration.email,
                password_hash: registration.password_hash,
                authenticator,
                passkey,
                recovery_code_hashes,
                registration_id: registration.id,
            })
            .await?;
        if !created {
            return Err(AuthError::EmailTaken);
        }
        if registration.guest_user_id.is_some() {
            self.end_other_sessions(registration.user_id, None).await?;
        }
        Ok(Registered {
            session: self
                .issue_session(registration.user_id, &registration.device_name)
                .await?,
            recovery_codes,
        })
    }

    pub(super) async fn confirmed_registration(
        &self,
        registration_id: Uuid,
    ) -> Result<PendingRegistration, AuthError> {
        let registration = self.open_registration(registration_id).await?;
        if !registration.email_confirmed {
            return Err(AuthError::ExpiredStep);
        }
        Ok(registration)
    }

    async fn open_registration(
        &self,
        registration_id: Uuid,
    ) -> Result<PendingRegistration, AuthError> {
        self.repository
            .pending_registration(registration_id)
            .await?
            .filter(|registration| registration.attempts < MAX_CODE_ATTEMPTS)
            .ok_or(AuthError::ExpiredStep)
    }

    #[tracing::instrument(skip_all)]
    pub async fn login(
        &self,
        email: &str,
        password: &str,
        device_name: &str,
        guest: Option<SessionUser>,
    ) -> Result<Uuid, AuthError> {
        let Some(login) = self
            .repository
            .password_login(&normalize_email(email))
            .await?
        else {
            credentials::verify_password(password, None).await?;
            return Err(AuthError::InvalidCredentials);
        };
        if !credentials::verify_password(password, Some(login.password_hash)).await? {
            return Err(AuthError::InvalidCredentials);
        }
        let challenge = LoginChallenge {
            id: Uuid::new_v4(),
            user_id: login.user_id,
            guest_user_id: guest.map(|guest| guest.user_id),
            device_name: device_name.to_string(),
            attempts: 0,
        };
        self.repository
            .create_login_challenge(&challenge, PENDING_STEP_TTL)
            .await?;
        Ok(challenge.id)
    }

    #[tracing::instrument(skip_all)]
    pub async fn complete_login(
        &self,
        challenge_id: Uuid,
        code: &str,
    ) -> Result<Session, AuthError> {
        let challenge = self
            .repository
            .login_challenge(challenge_id)
            .await?
            .filter(|challenge| challenge.attempts < MAX_CODE_ATTEMPTS)
            .ok_or(AuthError::ExpiredStep)?;
        if !self.check_second_factor(challenge.user_id, code).await? {
            self.repository.count_login_attempt(challenge_id).await?;
            return Err(AuthError::InvalidCode);
        }
        self.repository.delete_login_challenge(challenge_id).await?;
        self.log_into(
            challenge.user_id,
            challenge.guest_user_id,
            &challenge.device_name,
        )
        .await
    }

    pub(super) async fn reauthenticate(
        &self,
        user_id: Uuid,
        password: &str,
        code: &str,
    ) -> Result<(), AuthError> {
        let hash = self.repository.password_hash(user_id).await?;
        if hash.is_none() {
            return Err(AuthError::NotAllowed);
        }
        if !credentials::verify_password(password, hash).await?
            || !self.check_second_factor(user_id, code).await?
        {
            return Err(AuthError::InvalidCredentials);
        }
        Ok(())
    }

    pub(super) async fn check_second_factor(
        &self,
        user_id: Uuid,
        code: &str,
    ) -> Result<bool, AuthError> {
        let is_totp_code =
            code.trim().len() == 6 && code.trim().bytes().all(|b| b.is_ascii_digit());
        if is_totp_code {
            let Some(totp) = self.repository.totp(user_id).await? else {
                return Ok(false);
            };
            let Some(secret) = totp.secret else {
                return Ok(false);
            };
            return match check_totp(&secret, code) {
                Some(step) => Ok(self.repository.use_totp_step(user_id, step).await?),
                None => Ok(false),
            };
        }
        let code_hash = credentials::hash_code(&credentials::normalize_recovery_code(code));
        Ok(self
            .repository
            .use_recovery_code(user_id, &code_hash)
            .await?)
    }

    pub(super) async fn replace_recovery_codes(
        &self,
        user_id: Uuid,
    ) -> Result<Vec<String>, AuthError> {
        let (codes, hashes) = new_recovery_codes();
        self.repository
            .replace_recovery_codes(user_id, &hashes)
            .await?;
        Ok(codes)
    }
}

fn new_recovery_codes() -> (Vec<String>, Vec<String>) {
    let codes = credentials::new_recovery_codes();
    let hashes = codes
        .iter()
        .map(|code| credentials::hash_code(code))
        .collect();
    (codes, hashes)
}

pub(super) fn check_password_rules(password: &str) -> Result<(), AuthError> {
    match password.chars().count() {
        length if length < MIN_PASSWORD_LENGTH => Err(AuthError::PasswordTooShort),
        length if length > MAX_PASSWORD_LENGTH => Err(AuthError::PasswordTooLong),
        _ => Ok(()),
    }
}

pub(super) fn is_plausible_email(email: &str) -> bool {
    if email.len() > 254 {
        return false;
    }
    match email.split_once('@') {
        Some((local, domain)) => {
            !local.is_empty() && domain.contains('.') && !email.contains(char::is_whitespace)
        }
        None => false,
    }
}
