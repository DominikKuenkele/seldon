use uuid::Uuid;

use super::{
    AuthError, EMAIL_CODE_TTL, Handler, MAX_CODE_ATTEMPTS, credentials,
    direct::check_password_rules,
};
use crate::{
    entities::auth::Session,
    entities::user::{PasswordReset, SessionUser},
    libs::text::normalize_email,
};

pub struct PasswordResetCompletion<'a> {
    pub reset_id: Uuid,
    pub email_code: &'a str,
    pub second_factor: &'a str,
    pub new_password: Option<&'a str>,
    pub device_name: &'a str,
}

impl Handler {
    /// Answers the same whether or not the email has an account.
    #[tracing::instrument(skip_all)]
    pub async fn start_password_reset(
        &self,
        email: &str,
        device_language: Option<&str>,
    ) -> Result<Uuid, AuthError> {
        let email = normalize_email(email);
        let user_id = self.repository.direct_user_id(&email).await?;
        let code = credentials::new_numeric_code();
        let reset = PasswordReset {
            id: Uuid::new_v4(),
            user_id,
            email_code_hash: credentials::hash_code(&code),
            attempts: 0,
        };
        self.repository
            .create_password_reset(&reset, EMAIL_CODE_TTL)
            .await?;
        if user_id.is_some()
            && let Err(error) = self
                .mailer
                .send_password_reset_code(&email, &code, device_language)
                .await
        {
            tracing::error!("Sending the password reset email failed: {error:?}");
        }
        Ok(reset.id)
    }

    /// The emailed code alone isn't enough: a second factor keeps a mailbox
    /// takeover from becoming an account takeover. Without a new password it just
    /// signs in, e.g. so a passkey-only account can add a new passkey.
    #[tracing::instrument(skip_all, fields(user_id = tracing::field::Empty))]
    pub async fn complete_password_reset(
        &self,
        completion: PasswordResetCompletion<'_>,
        guest: Option<SessionUser>,
    ) -> Result<Session, AuthError> {
        if let Some(new_password) = completion.new_password {
            check_password_rules(new_password)?;
        }
        let reset = self
            .repository
            .password_reset(completion.reset_id)
            .await?
            .filter(|reset| reset.attempts < MAX_CODE_ATTEMPTS)
            .ok_or(AuthError::ExpiredStep)?;
        let email_code_matches =
            reset.email_code_hash == credentials::hash_code(completion.email_code.trim());
        let user_id = match reset.user_id {
            Some(user_id)
                if email_code_matches
                    && self
                        .check_second_factor(user_id, completion.second_factor)
                        .await? =>
            {
                user_id
            }
            _ => {
                self.repository
                    .count_password_reset_attempt(reset.id)
                    .await?;
                return Err(AuthError::InvalidCode);
            }
        };

        if let Some(new_password) = completion.new_password {
            let hash = credentials::hash_password(new_password).await?;
            self.repository.set_password(user_id, &hash).await?;
        }
        self.repository.delete_password_reset(reset.id).await?;
        self.end_other_sessions(user_id, None).await?;
        self.log_into(
            user_id,
            guest.map(|guest| guest.user_id),
            completion.device_name,
        )
        .await
    }
}
