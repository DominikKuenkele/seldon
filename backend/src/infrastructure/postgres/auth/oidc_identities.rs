use std::time::Duration;

use async_trait::async_trait;
use uuid::Uuid;

use super::{PgAuthRepository, seconds};
use crate::{
    domain::{auth::OidcIdentityRepository, error::StorageError},
    entities::user::OidcIdentity,
};

#[async_trait]
impl OidcIdentityRepository for PgAuthRepository {
    #[tracing::instrument(skip_all, name = "db.auth.identity_user")]
    async fn identity_user(
        &self,
        issuer: &str,
        subject: &str,
    ) -> Result<Option<Uuid>, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT user_id FROM oidc_identities WHERE issuer = $1 AND subject = $2",
        )
        .bind(issuer)
        .bind(subject)
        .fetch_optional(&self.pool)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.auth.save_identity")]
    async fn save_identity(&self, identity: &OidcIdentity) -> Result<(), StorageError> {
        let refresh_token = identity
            .refresh_token
            .as_deref()
            .map(|token| self.encrypt(token))
            .transpose()?;
        sqlx::query(
            "INSERT INTO oidc_identities (issuer, subject, user_id, refresh_token) \
             VALUES ($1, $2, $3, $4) \
             ON CONFLICT (issuer, subject) DO UPDATE SET \
             refresh_token = EXCLUDED.refresh_token, checked_at = NOW()",
        )
        .bind(&identity.issuer)
        .bind(&identity.subject)
        .bind(identity.user_id)
        .bind(refresh_token)
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.identities_due_for_check")]
    async fn identities_due_for_check(
        &self,
        checked_before: Duration,
    ) -> Result<Vec<OidcIdentity>, StorageError> {
        let rows: Vec<(String, String, Uuid, Option<Vec<u8>>)> = sqlx::query_as(
            "SELECT issuer, subject, user_id, refresh_token FROM oidc_identities \
             WHERE checked_at <= NOW() - make_interval(secs => $1)",
        )
        .bind(seconds(checked_before))
        .fetch_all(&self.pool)
        .await?;
        Ok(rows
            .into_iter()
            .map(|(issuer, subject, user_id, refresh_token)| OidcIdentity {
                issuer,
                subject,
                user_id,
                refresh_token: refresh_token.and_then(|token| self.decrypt(&token)),
            })
            .collect())
    }
}
