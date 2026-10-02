use super::{AuthError, Handler, Proof};
use crate::entities::notification::UserEvent;
use crate::entities::user::{SessionUser, UserKind};

impl Handler {
    #[tracing::instrument(skip_all, fields(user_id = %user.user_id))]
    pub async fn delete_account(
        &self,
        user: SessionUser,
        proof: Option<Proof<'_>>,
    ) -> Result<(), AuthError> {
        let profile = self
            .repository
            .profile(user.user_id)
            .await?
            .ok_or(AuthError::NotAllowed)?;
        if profile.kind == UserKind::Direct {
            self.prove(user, proof.ok_or(AuthError::NotAllowed)?)
                .await?;
        }
        self.accounts.delete_user(user.user_id).await?;
        self.notifier
            .publish(user.user_id, UserEvent::SessionsChanged);
        Ok(())
    }
}
