#![allow(clippy::unwrap_used)]

mod common;

use common::{
    PASSWORD, RegisteredUser, WEB_ORIGIN, auth_handler, mailer, new_email, password_proof,
    register, setup,
};
use seldon::{
    domain::auth::{AuthError, Handler, PasswordResetCompletion, Proof},
    entities::auth::{Registered, Session},
    entities::user::SessionUser,
};
use sqlx::PgPool;
use uuid::Uuid;
use webauthn_authenticator_rs::{WebauthnAuthenticator, softpasskey::SoftPasskey};
use webauthn_rs::prelude::{
    CreationChallengeResponse, PublicKeyCredential, RegisterPublicKeyCredential,
    RequestChallengeResponse, Url,
};
use webauthn_rs_proto::AllowCredentials;

/// The software authenticator can't keep discoverable keys, so the tests hand it
/// what a phone's passkey store would find on its own.
struct Device {
    authenticator: WebauthnAuthenticator<SoftPasskey>,
    origin: Url,
}

impl Device {
    fn new() -> Self {
        Self::at(WEB_ORIGIN)
    }

    fn at(origin: &str) -> Self {
        Self {
            authenticator: WebauthnAuthenticator::new(SoftPasskey::new(true)),
            origin: origin.parse().unwrap(),
        }
    }

    fn create(&mut self, mut options: CreationChallengeResponse) -> RegisterPublicKeyCredential {
        if let Some(selection) = options.public_key.authenticator_selection.as_mut() {
            selection.require_resident_key = false;
            selection.resident_key = None;
        }
        self.authenticator
            .do_registration(self.origin.clone(), options)
            .unwrap()
    }

    fn answer(
        &mut self,
        mut options: RequestChallengeResponse,
        credential_ids: &[Vec<u8>],
    ) -> PublicKeyCredential {
        options.public_key.allow_credentials = credential_ids
            .iter()
            .map(|id| AllowCredentials {
                type_: "public-key".to_string(),
                id: id.clone().into(),
                transports: None,
            })
            .collect();
        self.authenticator
            .do_authentication(self.origin.clone(), options)
            .unwrap()
    }
}

async fn credential_ids(pool: &PgPool, user_id: Uuid) -> Vec<Vec<u8>> {
    sqlx::query_scalar("SELECT credential_id FROM passkeys WHERE user_id = $1")
        .bind(user_id)
        .fetch_all(pool)
        .await
        .unwrap()
}

async fn session_of(auth: &Handler, token: &str) -> SessionUser {
    auth.verify_session(token).await.unwrap().unwrap()
}

async fn add_passkey(auth: &Handler, session: SessionUser, proof: Proof<'_>, device: &mut Device) {
    let started = auth
        .start_passkey_registration(session, proof, "Phone")
        .await
        .unwrap();
    let credential = device.create(started.options);
    auth.finish_passkey_registration(session, started.ceremony_id, &credential)
        .await
        .unwrap();
}

async fn passkey_sign_up(
    auth: &Handler,
    email: &str,
    password: Option<&str>,
    device: &mut Device,
) -> Registered {
    let registration = auth
        .start_registration(email, "phone", None, None)
        .await
        .unwrap();
    let code = mailer().last_code_for(email).unwrap();
    auth.confirm_registration_email(registration, &code, password)
        .await
        .unwrap();
    let started = auth.start_registration_passkey(registration).await.unwrap();
    let credential = device.create(started.options);
    auth.finish_registration_passkey(started.ceremony_id, &credential)
        .await
        .unwrap()
}

async fn passwordless_login(
    auth: &Handler,
    pool: &PgPool,
    user_id: Uuid,
    device: &mut Device,
) -> Result<Session, AuthError> {
    passwordless_login_with(auth, user_id, &credential_ids(pool, user_id).await, device).await
}

async fn passwordless_login_with(
    auth: &Handler,
    user_id: Uuid,
    credential_ids: &[Vec<u8>],
    device: &mut Device,
) -> Result<Session, AuthError> {
    let started = auth.start_passkey_login("laptop", None).await.unwrap();
    let mut credential = device.answer(started.options, credential_ids);
    credential.response.user_handle = Some(user_id.as_bytes().to_vec().into());
    auth.finish_passkey_login(started.ceremony_id, &credential)
        .await
}

async fn passkey_answer(
    auth: &Handler,
    pool: &PgPool,
    session: SessionUser,
    device: &mut Device,
) -> (Uuid, PublicKeyCredential) {
    let started = auth.start_reauthentication(session).await.unwrap();
    let ids = credential_ids(pool, session.user_id).await;
    (started.ceremony_id, device.answer(started.options, &ids))
}

fn passkey_proof(answer: &(Uuid, PublicKeyCredential)) -> Proof<'_> {
    Proof::Passkey {
        ceremony_id: answer.0,
        credential: &answer.1,
    }
}

async fn user_with_passkey(
    auth: &Handler,
    name: &str,
    device: &mut Device,
) -> (RegisteredUser, SessionUser) {
    let user = register(auth, name).await;
    let session = session_of(auth, &user.token).await;
    add_passkey(auth, session, password_proof(&user, 0), device).await;
    (user, session)
}

#[tokio::test]
async fn a_passkey_signs_in_without_password_or_code() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let mut phone = Device::new();
    let (user, _) = user_with_passkey(&auth, "passkey", &mut phone).await;

    let session = passwordless_login(&auth, &pool, user.user_id, &mut phone)
        .await
        .unwrap();

    assert_eq!(session.user_id, user.user_id);
    let passkeys = auth.passkeys(user.user_id).await.unwrap();
    assert!(passkeys[0].last_used_at_ms.is_some());
}

#[tokio::test]
async fn an_account_can_be_created_with_only_a_passkey() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let mut phone = Device::new();
    let email = new_email("passwordless");

    let registered = passkey_sign_up(&auth, &email, None, &mut phone).await;

    assert_eq!(registered.recovery_codes.len(), 10);
    let security = auth
        .account_security(registered.session.user_id)
        .await
        .unwrap();
    assert!(!security.has_password && !security.has_authenticator);
    assert_eq!(security.passkeys.len(), 1);
    assert!(matches!(
        auth.login(&email, "whatever you try", "laptop", None).await,
        Err(AuthError::InvalidCredentials)
    ));
    let session = passwordless_login(&auth, &pool, registered.session.user_id, &mut phone)
        .await
        .unwrap();
    assert_eq!(session.user_id, registered.session.user_id);
}

#[tokio::test]
async fn a_password_account_can_use_a_passkey_instead_of_the_app() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let mut key = Device::new();
    let email = new_email("password-and-key");
    let registered = passkey_sign_up(&auth, &email, Some(PASSWORD), &mut key).await;

    let challenge = auth.login(&email, PASSWORD, "laptop", None).await.unwrap();
    let started = auth.start_passkey_second_factor(challenge).await.unwrap();
    let ids = credential_ids(&pool, registered.session.user_id).await;
    let credential = key.answer(started.options, &ids);
    let session = auth
        .finish_passkey_second_factor(started.ceremony_id, &credential)
        .await
        .unwrap();

    assert_eq!(session.user_id, registered.session.user_id);
}

#[tokio::test]
async fn the_authenticator_app_needs_a_password() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let email = new_email("app-only");
    let registration = auth
        .start_registration(&email, "phone", None, None)
        .await
        .unwrap();
    let code = mailer().last_code_for(&email).unwrap();
    auth.confirm_registration_email(registration, &code, None)
        .await
        .unwrap();

    assert!(matches!(
        auth.start_registration_authenticator(registration).await,
        Err(AuthError::NotAllowed)
    ));
}

#[tokio::test]
async fn the_last_way_in_cannot_be_removed() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let mut phone = Device::new();
    let registered = passkey_sign_up(&auth, &new_email("last"), None, &mut phone).await;
    let session = session_of(&auth, &registered.session.token).await;
    let only_passkey = auth.passkeys(session.user_id).await.unwrap()[0].id;

    let answer = passkey_answer(&auth, &pool, session, &mut phone).await;
    assert!(matches!(
        auth.delete_passkey(session, passkey_proof(&answer), only_passkey)
            .await,
        Err(AuthError::LastWayIn)
    ));

    let answer = passkey_answer(&auth, &pool, session, &mut phone).await;
    add_passkey(&auth, session, passkey_proof(&answer), &mut phone).await;
    let answer = passkey_answer(&auth, &pool, session, &mut phone).await;
    assert!(
        auth.delete_passkey(session, passkey_proof(&answer), only_passkey)
            .await
            .unwrap()
    );
}

#[tokio::test]
async fn the_app_can_only_go_once_a_passkey_can_take_over() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "switcher").await;
    let session = session_of(&auth, &user.token).await;

    assert!(matches!(
        auth.remove_authenticator(session, password_proof(&user, 0))
            .await,
        Err(AuthError::LastWayIn)
    ));

    let mut key = Device::new();
    add_passkey(&auth, session, password_proof(&user, 1), &mut key).await;
    auth.remove_authenticator(session, password_proof(&user, 2))
        .await
        .unwrap();
    assert!(
        !auth
            .account_security(user.user_id)
            .await
            .unwrap()
            .has_authenticator
    );
}

#[tokio::test]
async fn a_passkey_only_account_recovers_with_the_email_and_a_recovery_code() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let email = new_email("lost-phone");
    let registered = passkey_sign_up(&auth, &email, None, &mut Device::new()).await;

    let reset_id = auth.start_password_reset(&email, None).await.unwrap();
    let email_code = mailer().last_code_for(&email).unwrap();
    let session = auth
        .complete_password_reset(
            PasswordResetCompletion {
                reset_id,
                email_code: &email_code,
                second_factor: &registered.recovery_codes[0],
                new_password: None,
                device_name: "new phone",
            },
            None,
        )
        .await
        .unwrap();

    assert_eq!(session.user_id, registered.session.user_id);
}

#[tokio::test]
async fn a_passkey_created_for_another_site_is_refused() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "phished").await;
    let session = session_of(&auth, &user.token).await;
    let started = auth
        .start_passkey_registration(session, password_proof(&user, 0), "Phone")
        .await
        .unwrap();

    let mut options = started.options;
    options.public_key.rp.id = "evil.example".to_string();
    let credential = Device::at("https://evil.example").create(options);

    assert!(matches!(
        auth.finish_passkey_registration(session, started.ceremony_id, &credential)
            .await,
        Err(AuthError::PasskeyRejected)
    ));
    assert!(auth.passkeys(user.user_id).await.unwrap().is_empty());
}

#[tokio::test]
async fn adding_a_passkey_needs_proof_it_is_you() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "careful").await;
    let session = session_of(&auth, &user.token).await;

    let wrong = Proof::Password {
        password: "wrong password!",
        code: &user.recovery_codes[0],
    };
    assert!(matches!(
        auth.start_passkey_registration(session, wrong, "x").await,
        Err(AuthError::InvalidCredentials)
    ));
}

#[tokio::test]
async fn each_passkey_answer_is_accepted_once() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let mut phone = Device::new();
    let (user, _) = user_with_passkey(&auth, "replay", &mut phone).await;
    let challenge = auth
        .login(&user.email, PASSWORD, "laptop", None)
        .await
        .unwrap();
    let started = auth.start_passkey_second_factor(challenge).await.unwrap();
    let ids = credential_ids(&pool, user.user_id).await;
    let credential = phone.answer(started.options, &ids);
    auth.finish_passkey_second_factor(started.ceremony_id, &credential)
        .await
        .unwrap();

    assert!(matches!(
        auth.finish_passkey_second_factor(started.ceremony_id, &credential)
            .await,
        Err(AuthError::ExpiredStep)
    ));
}

#[tokio::test]
async fn a_deleted_passkey_no_longer_signs_in() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let mut phone = Device::new();
    let (user, session) = user_with_passkey(&auth, "removed", &mut phone).await;
    let ids = credential_ids(&pool, user.user_id).await;
    let passkey = auth.passkeys(user.user_id).await.unwrap().remove(0);

    assert!(
        auth.delete_passkey(session, password_proof(&user, 1), passkey.id)
            .await
            .unwrap()
    );

    assert!(matches!(
        passwordless_login_with(&auth, user.user_id, &ids, &mut phone).await,
        Err(AuthError::PasskeyRejected)
    ));
}

#[tokio::test]
async fn two_removals_at_once_cannot_lock_the_account_out() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let mut key = Device::new();
    let (user, session) = user_with_passkey(&auth, "racing", &mut key).await;
    let passkey = auth.passkeys(user.user_id).await.unwrap()[0].id;

    let (app_removed, passkey_removed) = tokio::join!(
        auth.remove_authenticator(session, password_proof(&user, 1)),
        auth.delete_passkey(session, password_proof(&user, 2), passkey),
    );

    let outcomes = [app_removed.is_ok(), passkey_removed.is_ok()];
    assert_eq!(outcomes.iter().filter(|removed| **removed).count(), 1);
    let security = auth.account_security(user.user_id).await.unwrap();
    assert!(security.has_authenticator || !security.passkeys.is_empty());
}
