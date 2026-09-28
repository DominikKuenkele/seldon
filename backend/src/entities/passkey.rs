use uuid::Uuid;
use webauthn_rs::prelude::{
    DiscoverableAuthentication, Passkey, PasskeyAuthentication, PasskeyRegistration,
};

#[derive(Debug, Clone)]
pub struct StoredPasskey {
    pub id: Uuid,
    pub user_id: Uuid,
    pub name: String,
    pub key: Passkey,
    pub created_at_ms: i64,
    pub last_used_at_ms: Option<i64>,
}

pub enum PasskeyCeremony {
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
