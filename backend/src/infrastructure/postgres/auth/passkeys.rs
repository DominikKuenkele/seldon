use std::time::Duration;

use async_trait::async_trait;
use serde::{Deserialize, Serialize};
use sqlx::types::Json;
use uuid::Uuid;
use webauthn_rs::prelude::{
    DiscoverableAuthentication, Passkey, PasskeyAuthentication, PasskeyRegistration,
};

use super::{PgAuthRepository, insert_passkey, seconds};
use crate::{
    domain::{auth::PasskeyRepository, error::StorageError},
    entities::passkey::{PasskeyCeremony, StoredPasskey},
};

#[derive(Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
enum CeremonyJson {
    SignUp {
        registration_id: Uuid,
        state: PasskeyRegistration,
    },
    Reauthentication {
        user_id: Uuid,
        state: PasskeyAuthentication,
    },
    Registration {
        user_id: Uuid,
        name: String,
        state: PasskeyRegistration,
    },
    Login {
        guest_user_id: Option<Uuid>,
        device_name: String,
        state: DiscoverableAuthentication,
    },
    SecondFactor {
        login_challenge_id: Uuid,
        state: PasskeyAuthentication,
    },
}

impl From<&PasskeyCeremony> for CeremonyJson {
    fn from(ceremony: &PasskeyCeremony) -> Self {
        match ceremony {
            PasskeyCeremony::SignUp {
                registration_id,
                state,
            } => Self::SignUp {
                registration_id: *registration_id,
                state: state.clone(),
            },
            PasskeyCeremony::Reauthentication { user_id, state } => Self::Reauthentication {
                user_id: *user_id,
                state: state.clone(),
            },
            PasskeyCeremony::Registration {
                user_id,
                name,
                state,
            } => Self::Registration {
                user_id: *user_id,
                name: name.clone(),
                state: state.clone(),
            },
            PasskeyCeremony::Login {
                guest_user_id,
                device_name,
                state,
            } => Self::Login {
                guest_user_id: *guest_user_id,
                device_name: device_name.clone(),
                state: state.clone(),
            },
            PasskeyCeremony::SecondFactor {
                login_challenge_id,
                state,
            } => Self::SecondFactor {
                login_challenge_id: *login_challenge_id,
                state: state.clone(),
            },
        }
    }
}

impl From<CeremonyJson> for PasskeyCeremony {
    fn from(ceremony: CeremonyJson) -> Self {
        match ceremony {
            CeremonyJson::SignUp {
                registration_id,
                state,
            } => Self::SignUp {
                registration_id,
                state,
            },
            CeremonyJson::Reauthentication { user_id, state } => {
                Self::Reauthentication { user_id, state }
            }
            CeremonyJson::Registration {
                user_id,
                name,
                state,
            } => Self::Registration {
                user_id,
                name,
                state,
            },
            CeremonyJson::Login {
                guest_user_id,
                device_name,
                state,
            } => Self::Login {
                guest_user_id,
                device_name,
                state,
            },
            CeremonyJson::SecondFactor {
                login_challenge_id,
                state,
            } => Self::SecondFactor {
                login_challenge_id,
                state,
            },
        }
    }
}

type PasskeyRow = (Uuid, String, Json<Passkey>, i64, Option<i64>);

#[async_trait]
impl PasskeyRepository for PgAuthRepository {
    #[tracing::instrument(skip_all, name = "db.auth.add_passkey")]
    async fn add_passkey(&self, passkey: &StoredPasskey) -> Result<bool, StorageError> {
        insert_passkey(&self.pool, passkey).await
    }

    #[tracing::instrument(skip_all, name = "db.auth.passkeys")]
    async fn passkeys(&self, user_id: Uuid) -> Result<Vec<StoredPasskey>, StorageError> {
        let rows: Vec<PasskeyRow> = sqlx::query_as(
            "SELECT id, name, credential, \
             (EXTRACT(EPOCH FROM created_at) * 1000)::BIGINT, \
             (EXTRACT(EPOCH FROM last_used_at) * 1000)::BIGINT \
             FROM passkeys WHERE user_id = $1 ORDER BY created_at",
        )
        .bind(user_id)
        .fetch_all(&self.pool)
        .await?;
        Ok(rows
            .into_iter()
            .map(
                |(id, name, Json(key), created_at_ms, last_used_at_ms)| StoredPasskey {
                    id,
                    user_id,
                    name,
                    key,
                    created_at_ms,
                    last_used_at_ms,
                },
            )
            .collect())
    }

    #[tracing::instrument(skip_all, name = "db.auth.save_passkey_use")]
    async fn save_passkey_use(&self, id: Uuid, key: &Passkey) -> Result<(), StorageError> {
        sqlx::query("UPDATE passkeys SET credential = $2, last_used_at = NOW() WHERE id = $1")
            .bind(id)
            .bind(Json(key))
            .execute(&self.pool)
            .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.create_ceremony")]
    async fn create_ceremony(
        &self,
        id: Uuid,
        ceremony: &PasskeyCeremony,
        ttl: Duration,
    ) -> Result<(), StorageError> {
        sqlx::query(
            "INSERT INTO passkey_ceremonies (id, state, expires_at) \
             VALUES ($1, $2, NOW() + make_interval(secs => $3))",
        )
        .bind(id)
        .bind(Json(CeremonyJson::from(ceremony)))
        .bind(seconds(ttl))
        .execute(&self.pool)
        .await?;
        Ok(())
    }

    #[tracing::instrument(skip_all, name = "db.auth.take_ceremony")]
    async fn take_ceremony(&self, id: Uuid) -> Result<Option<PasskeyCeremony>, StorageError> {
        let state: Option<Json<CeremonyJson>> = sqlx::query_scalar(
            "DELETE FROM passkey_ceremonies WHERE id = $1 AND expires_at > NOW() RETURNING state",
        )
        .bind(id)
        .fetch_optional(&self.pool)
        .await?;
        Ok(state.map(|Json(ceremony)| ceremony.into()))
    }
}
