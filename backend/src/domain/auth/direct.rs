use uuid::Uuid;

use super::{
    AuthError, EMAIL_CODE_TTL, Handler, MAX_CODE_ATTEMPTS, PENDING_STEP_TTL, Session,
    credentials::{self, check_totp},
    normalize_email,
};
use crate::{
    domain::notification::UserEvent,
    entities::user::{LoginChallenge, PendingRegistration, SessionUser, UserKind},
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
    pub async fn register(
        &self,
        email: &str,
        password: &str,
        device_name: &str,
        guest: Option<SessionUser>,
    ) -> Result<AuthenticatorSetup, AuthError> {
        let email = normalize_email(email);
        if !is_plausible_email(&email) {
            return Err(AuthError::InvalidEmail);
        }
        check_password_rules(password)?;
        if self.repository.direct_email_taken(&email).await? {
            return Err(AuthError::EmailTaken);
        }
        let registration = PendingRegistration {
            id: Uuid::new_v4(),
            password_hash: credentials::hash_password(password).await?,
            totp_secret: credentials::new_totp_secret(),
            guest_user_id: guest.map(|guest| guest.user_id),
            device_name: device_name.to_string(),
            attempts: 0,
            email,
        };
        self.repository
            .create_pending_registration(&registration, PENDING_STEP_TTL)
            .await?;
        Ok(AuthenticatorSetup {
            id: registration.id,
            secret: credentials::totp_secret_text(&registration.totp_secret),
            otpauth_url: credentials::totp_url(&registration.totp_secret, &registration.email)?,
        })
    }

    pub async fn confirm_registration(
        &self,
        registration_id: Uuid,
        code: &str,
        device_language: Option<&str>,
    ) -> Result<Registered, AuthError> {
        let registration = self
            .repository
            .pending_registration(registration_id)
            .await?
            .filter(|registration| registration.attempts < MAX_CODE_ATTEMPTS)
            .ok_or(AuthError::ExpiredStep)?;
        let Some(step) = check_totp(&registration.totp_secret, code) else {
            self.repository
                .count_registration_attempt(registration_id)
                .await?;
            return Err(AuthError::InvalidCode);
        };

        let user_id = match registration.guest_user_id {
            Some(guest_id) => {
                let upgraded = self
                    .repository
                    .upgrade_guest(guest_id, UserKind::Direct, Some(&registration.email), false)
                    .await?;
                upgraded.then_some(guest_id)
            }
            None => {
                let user_id = Uuid::new_v4();
                let created = self
                    .repository
                    .create_user(user_id, UserKind::Direct, Some(&registration.email), false)
                    .await?;
                created.then_some(user_id)
            }
        }
        .ok_or(AuthError::EmailTaken)?;
        self.repository
            .delete_pending_registration(registration_id)
            .await?;
        self.repository
            .set_password(user_id, &registration.password_hash)
            .await?;
        self.repository
            .set_totp(user_id, &registration.totp_secret, step)
            .await?;
        let recovery_codes = self.replace_recovery_codes(user_id).await?;
        if registration.guest_user_id.is_some() {
            self.end_other_sessions(user_id, None).await?;
        }
        self.send_email_verification(user_id, device_language)
            .await?;

        Ok(Registered {
            session: self
                .issue_session(user_id, &registration.device_name)
                .await?,
            recovery_codes,
        })
    }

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

    pub async fn change_password(
        &self,
        user: SessionUser,
        current_password: &str,
        code: &str,
        new_password: &str,
    ) -> Result<(), AuthError> {
        check_password_rules(new_password)?;
        self.reauthenticate(user.user_id, current_password, code)
            .await?;
        let hash = credentials::hash_password(new_password).await?;
        self.repository.set_password(user.user_id, &hash).await?;
        self.end_other_sessions(user.user_id, Some(user.session_id))
            .await
    }

    pub async fn start_authenticator_replacement(
        &self,
        user: SessionUser,
        password: &str,
        code: &str,
    ) -> Result<AuthenticatorSetup, AuthError> {
        self.reauthenticate(user.user_id, password, code).await?;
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

    pub async fn confirm_authenticator_replacement(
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

    pub async fn send_email_verification(
        &self,
        user_id: Uuid,
        device_language: Option<&str>,
    ) -> Result<(), AuthError> {
        let profile = self
            .repository
            .profile(user_id)
            .await?
            .filter(|profile| profile.kind == UserKind::Direct && !profile.email_verified)
            .ok_or(AuthError::NotAllowed)?;
        let Some(email) = profile.email else {
            return Err(AuthError::NotAllowed);
        };
        let code = credentials::new_numeric_code();
        self.repository
            .set_email_verification(user_id, &credentials::hash_code(&code), EMAIL_CODE_TTL)
            .await?;
        if let Err(error) = self
            .mailer
            .send_verification_code(
                &email,
                &code,
                profile.language.as_deref().or(device_language),
            )
            .await
        {
            tracing::error!(%user_id, "Sending the verification email failed: {error:?}");
        }
        Ok(())
    }

    pub async fn verify_email(&self, user_id: Uuid, code: &str) -> Result<(), AuthError> {
        let verification = self
            .repository
            .email_verification(user_id)
            .await?
            .filter(|verification| verification.attempts < MAX_CODE_ATTEMPTS)
            .ok_or(AuthError::ExpiredStep)?;
        if verification.code_hash != credentials::hash_code(code.trim()) {
            self.repository.count_verification_attempt(user_id).await?;
            return Err(AuthError::InvalidCode);
        }
        self.repository.mark_email_verified(user_id).await?;
        self.repository.delete_email_verification(user_id).await?;
        self.notifier.publish(user_id, UserEvent::ProfileChanged);
        Ok(())
    }

    async fn reauthenticate(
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

    async fn check_second_factor(&self, user_id: Uuid, code: &str) -> Result<bool, AuthError> {
        let is_totp_code =
            code.trim().len() == 6 && code.trim().bytes().all(|b| b.is_ascii_digit());
        if is_totp_code {
            let Some(totp) = self.repository.totp(user_id).await? else {
                return Ok(false);
            };
            return match check_totp(&totp.secret, code) {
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

    async fn replace_recovery_codes(&self, user_id: Uuid) -> Result<Vec<String>, AuthError> {
        let codes = credentials::new_recovery_codes();
        let hashes: Vec<String> = codes
            .iter()
            .map(|code| credentials::hash_code(code))
            .collect();
        self.repository
            .replace_recovery_codes(user_id, &hashes)
            .await?;
        Ok(codes)
    }
}

fn check_password_rules(password: &str) -> Result<(), AuthError> {
    match password.chars().count() {
        length if length < MIN_PASSWORD_LENGTH => Err(AuthError::PasswordTooShort),
        length if length > MAX_PASSWORD_LENGTH => Err(AuthError::PasswordTooLong),
        _ => Ok(()),
    }
}

fn is_plausible_email(email: &str) -> bool {
    match email.split_once('@') {
        Some((local, domain)) => {
            !local.is_empty() && domain.contains('.') && !email.contains(char::is_whitespace)
        }
        None => false,
    }
}
