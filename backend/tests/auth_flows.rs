#![allow(clippy::unwrap_used)]

mod common;

use std::sync::{Arc, Mutex};

use async_trait::async_trait;
use common::{
    PASSWORD, auth_handler, auth_handler_with, command_handler, create_basket, mailer, new_email,
    password_proof, register, setup, sharing_handler, start_sign_up, totp_code,
};
use seldon::{
    domain::auth::{AuthError, OidcError, OidcLogin, OidcProvider, PasswordResetCompletion},
    entities::{
        auth::{OidcTokens, RefreshedTokens},
        command::{Command, CommandOutcome},
        membership::SharedEntity,
        sync::ChangedEntity,
        user::{OidcClaims, OidcProviderInfo, UserKind},
    },
    infrastructure::notification::InProcessChangeNotifier,
};
use sqlx::PgPool;
use uuid::Uuid;

async fn visible_baskets(pool: &PgPool, user_id: Uuid) -> Vec<Uuid> {
    sqlx::query_scalar("SELECT basket_id FROM basket_members WHERE user_id = $1 ORDER BY basket_id")
        .bind(user_id)
        .fetch_all(pool)
        .await
        .unwrap()
}

async fn user_exists(pool: &PgPool, user_id: Uuid) -> bool {
    sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM users WHERE id = $1)")
        .bind(user_id)
        .fetch_one(pool)
        .await
        .unwrap()
}

#[tokio::test]
async fn an_account_only_exists_once_its_authenticator_is_confirmed() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let email = new_email("abandon");

    let abandoned = start_sign_up(&auth, &email, None).await;
    assert!(matches!(
        auth.confirm_registration(abandoned.id, "000000").await,
        Err(AuthError::InvalidCode)
    ));
    let retried = start_sign_up(&auth, &email, None).await;
    let registered = auth
        .confirm_registration(retried.id, &totp_code(&retried.secret, 0))
        .await
        .unwrap();

    assert!(user_exists(&pool, registered.session.user_id).await);
    assert!(matches!(
        auth.confirm_registration(abandoned.id, &totp_code(&abandoned.secret, 0))
            .await,
        Err(AuthError::EmailTaken)
    ));
}

#[tokio::test]
async fn signing_up_with_a_taken_email_reveals_nothing() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let existing = register(&auth, "taken").await;
    let codes_before = mailer().codes_sent_to(&existing.email);

    let registration = auth
        .start_registration(&existing.email, "phone", None, None)
        .await;

    assert!(registration.is_ok(), "answers like any other sign-up");
    assert!(mailer().warned_about_existing_account(&existing.email));
    assert_eq!(mailer().codes_sent_to(&existing.email), codes_before);
    let old_code = mailer().last_code_for(&existing.email).unwrap();
    assert!(matches!(
        auth.confirm_registration_email(registration.unwrap(), &old_code, Some(PASSWORD))
            .await,
        Err(AuthError::InvalidCode)
    ));
}

#[tokio::test]
async fn guessing_a_sign_up_code_is_cut_off_after_a_few_tries() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let email = new_email("guess");
    let registration = auth
        .start_registration(&email, "phone", None, None)
        .await
        .unwrap();

    for _ in 0..5 {
        let _ = auth
            .confirm_registration_email(registration, "000000", Some(PASSWORD))
            .await;
    }

    let code = mailer().last_code_for(&email).unwrap();
    assert!(matches!(
        auth.confirm_registration_email(registration, &code, Some(PASSWORD))
            .await,
        Err(AuthError::ExpiredStep)
    ));
}

#[tokio::test]
async fn a_password_alone_never_logs_in() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "two-factor").await;

    for (email, password) in [
        (user.email.as_str(), "wrong password!"),
        ("nobody@example.test", PASSWORD),
    ] {
        assert!(matches!(
            auth.login(email, password, "laptop", None).await,
            Err(AuthError::InvalidCredentials)
        ));
    }

    let challenge = auth
        .login(&user.email, PASSWORD, "laptop", None)
        .await
        .unwrap();
    assert!(matches!(
        auth.complete_login(challenge, "123456").await,
        Err(AuthError::InvalidCode)
    ));
    let session = auth
        .complete_login(challenge, &totp_code(&user.secret, 1))
        .await
        .unwrap();
    assert_eq!(session.user_id, user.user_id);
}

#[tokio::test]
async fn every_second_factor_code_works_only_once() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "replay").await;
    let login = || auth.login(&user.email, PASSWORD, "laptop", None);

    let code = totp_code(&user.secret, 1);
    auth.complete_login(login().await.unwrap(), &code)
        .await
        .unwrap();
    assert!(matches!(
        auth.complete_login(login().await.unwrap(), &code).await,
        Err(AuthError::InvalidCode)
    ));

    let recovery_code = user.recovery_codes[0].to_uppercase();
    auth.complete_login(login().await.unwrap(), &recovery_code)
        .await
        .unwrap();
    assert!(matches!(
        auth.complete_login(login().await.unwrap(), &recovery_code)
            .await,
        Err(AuthError::InvalidCode)
    ));
}

#[tokio::test]
async fn a_revoked_or_long_idle_session_stops_working() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "sessions").await;
    let tablet = auth
        .complete_login(
            auth.login(&user.email, PASSWORD, "tablet", None)
                .await
                .unwrap(),
            &user.recovery_codes[0],
        )
        .await
        .unwrap();

    let devices = auth.sessions(user.user_id).await.unwrap();
    assert_eq!(devices.len(), 2);
    let tablet_session = auth
        .verify_session(&tablet.token)
        .await
        .unwrap()
        .unwrap()
        .session_id;
    assert!(
        auth.revoke_session(user.user_id, tablet_session)
            .await
            .unwrap()
    );
    assert!(auth.verify_session(&tablet.token).await.unwrap().is_none());

    sqlx::query("UPDATE sessions SET last_used_at = NOW() - INTERVAL '91 days' WHERE user_id = $1")
        .bind(user.user_id)
        .execute(&pool)
        .await
        .unwrap();
    assert!(auth.verify_session(&user.token).await.unwrap().is_none());
}

#[tokio::test]
async fn using_a_session_keeps_it_alive() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "sliding").await;
    sqlx::query("UPDATE sessions SET last_used_at = NOW() - INTERVAL '89 days' WHERE user_id = $1")
        .bind(user.user_id)
        .execute(&pool)
        .await
        .unwrap();

    assert!(auth.verify_session(&user.token).await.unwrap().is_some());
    sqlx::query(
        "UPDATE sessions SET last_used_at = last_used_at - INTERVAL '2 days' WHERE user_id = $1",
    )
    .bind(user.user_id)
    .execute(&pool)
    .await
    .unwrap();
    assert!(auth.verify_session(&user.token).await.unwrap().is_some());
}

#[tokio::test]
async fn changing_the_password_signs_out_every_other_device() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "password").await;
    let other = auth
        .complete_login(
            auth.login(&user.email, PASSWORD, "tablet", None)
                .await
                .unwrap(),
            &user.recovery_codes[0],
        )
        .await
        .unwrap();
    let current = auth.verify_session(&user.token).await.unwrap().unwrap();

    auth.set_password(current, password_proof(&user, 1), "a brand new passphrase")
        .await
        .unwrap();

    assert!(auth.verify_session(&user.token).await.unwrap().is_some());
    assert!(auth.verify_session(&other.token).await.unwrap().is_none());
    assert!(matches!(
        auth.login(&user.email, PASSWORD, "laptop", None).await,
        Err(AuthError::InvalidCredentials)
    ));
}

#[tokio::test]
async fn a_new_authenticator_replaces_the_old_one_only_once_confirmed() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "authenticator").await;
    let current = auth.verify_session(&user.token).await.unwrap().unwrap();

    let replacement = auth
        .start_authenticator_setup(current, password_proof(&user, 0))
        .await
        .unwrap();
    let challenge = auth
        .login(&user.email, PASSWORD, "laptop", None)
        .await
        .unwrap();
    assert!(
        auth.complete_login(challenge, &totp_code(&user.secret, 1))
            .await
            .is_ok(),
        "the old authenticator still works until the new one is confirmed"
    );

    let recovery_codes = auth
        .confirm_authenticator_setup(current, &totp_code(&replacement.secret, 0))
        .await
        .unwrap();
    assert_ne!(recovery_codes, user.recovery_codes);
    let challenge = auth
        .login(&user.email, PASSWORD, "laptop", None)
        .await
        .unwrap();
    assert!(matches!(
        auth.complete_login(challenge, &user.recovery_codes[1])
            .await,
        Err(AuthError::InvalidCode)
    ));
}

#[tokio::test]
async fn a_new_account_can_be_shared_with_right_away() {
    let (pool, owner) = setup().await;
    let commands = command_handler(&pool);
    let basket = Uuid::new_v4();
    create_basket(&commands, owner, basket).await;
    let friend = register(&auth_handler(&pool), "friend").await;

    sharing_handler(&pool)
        .add(owner, SharedEntity::Basket(basket), &friend.email)
        .await
        .unwrap();

    assert_eq!(visible_baskets(&pool, friend.user_id).await, vec![basket]);
}

#[tokio::test]
async fn a_guest_signing_up_keeps_their_data() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let commands = command_handler(&pool);
    let guest = auth.start_guest("phone").await.unwrap();
    let basket = Uuid::new_v4();
    create_basket(&commands, guest.user_id, basket).await;
    let guest_session = auth.verify_session(&guest.token).await.unwrap().unwrap();
    assert_eq!(guest_session.kind, UserKind::Anonymous);

    let setup = start_sign_up(&auth, &new_email("guest"), Some(guest_session)).await;
    let registered = auth
        .confirm_registration(setup.id, &totp_code(&setup.secret, 0))
        .await
        .unwrap();

    assert_eq!(registered.session.user_id, guest.user_id);
    assert_eq!(visible_baskets(&pool, guest.user_id).await, vec![basket]);
    let profile = auth.profile(guest.user_id).await.unwrap().unwrap();
    assert_eq!(profile.kind, UserKind::Direct);
    assert!(auth.verify_session(&guest.token).await.unwrap().is_none());
}

#[tokio::test]
async fn a_guest_logging_into_an_existing_account_brings_their_data_along() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let commands = command_handler(&pool);
    let user = register(&auth, "merge").await;
    let own_basket = Uuid::new_v4();
    create_basket(&commands, user.user_id, own_basket).await;
    let guest = auth.start_guest("new phone").await.unwrap();
    let guest_basket = Uuid::new_v4();
    create_basket(&commands, guest.user_id, guest_basket).await;
    let guest_session = auth.verify_session(&guest.token).await.unwrap();

    let challenge = auth
        .login(&user.email, PASSWORD, "new phone", guest_session)
        .await
        .unwrap();
    let session = auth
        .complete_login(challenge, &user.recovery_codes[0])
        .await
        .unwrap();

    assert_eq!(session.user_id, user.user_id);
    let mut expected = vec![own_basket, guest_basket];
    expected.sort();
    assert_eq!(visible_baskets(&pool, user.user_id).await, expected);
    assert!(!user_exists(&pool, guest.user_id).await);
    let pulled = commands.pull_changes(user.user_id, 0, 100).await.unwrap();
    assert!(
        pulled.changes.iter().any(|change| matches!(
            change.entity,
            seldon::entities::sync::ChangedEntity::Basket { id, .. } if id == guest_basket
        )),
        "the account's other devices learn about the guest's basket"
    );
}

#[tokio::test]
async fn a_guest_logging_in_does_not_revive_their_deleted_baskets() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let commands = command_handler(&pool);
    let user = register(&auth, "revive").await;
    let guest = auth.start_guest("phone").await.unwrap();
    let deleted_basket = Uuid::new_v4();
    create_basket(&commands, guest.user_id, deleted_basket).await;
    let deleted = common::execute(
        &commands,
        guest.user_id,
        Command::DeleteBasket {
            basket_id: deleted_basket,
            expected_version: 1,
        },
    )
    .await;
    assert_eq!(deleted, CommandOutcome::Accepted);
    let guest_session = auth.verify_session(&guest.token).await.unwrap();

    let challenge = auth
        .login(&user.email, PASSWORD, "phone", guest_session)
        .await
        .unwrap();
    auth.complete_login(challenge, &user.recovery_codes[0])
        .await
        .unwrap();

    let pulled = commands.pull_changes(user.user_id, 0, 100).await.unwrap();
    assert!(
        !pulled.changes.iter().any(|change| matches!(
            change.entity,
            ChangedEntity::Basket { id, snapshot: Some(_), .. } if id == deleted_basket
        )),
        "the account must not receive the deleted basket"
    );
}

#[tokio::test]
async fn a_guest_that_signed_up_meanwhile_is_not_merged_away_by_a_login() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let commands = command_handler(&pool);
    let user = register(&auth, "existing").await;
    let guest = auth.start_guest("phone").await.unwrap();
    let basket = Uuid::new_v4();
    create_basket(&commands, guest.user_id, basket).await;
    let guest_session = auth.verify_session(&guest.token).await.unwrap();
    let challenge = auth
        .login(&user.email, PASSWORD, "phone", guest_session)
        .await
        .unwrap();

    let setup = start_sign_up(&auth, &new_email("guest"), guest_session).await;
    auth.confirm_registration(setup.id, &totp_code(&setup.secret, 0))
        .await
        .unwrap();
    auth.complete_login(challenge, &user.recovery_codes[0])
        .await
        .unwrap();

    assert!(user_exists(&pool, guest.user_id).await);
    assert_eq!(visible_baskets(&pool, guest.user_id).await, vec![basket]);
    assert!(visible_baskets(&pool, user.user_id).await.is_empty());
}

#[tokio::test]
async fn guests_cannot_share() {
    let (pool, friend) = setup().await;
    let auth = auth_handler(&pool);
    let commands = command_handler(&pool);
    let guest = auth.start_guest("phone").await.unwrap();
    let basket = Uuid::new_v4();
    create_basket(&commands, guest.user_id, basket).await;

    let shared = sharing_handler(&pool)
        .add(
            guest.user_id,
            SharedEntity::Basket(basket),
            &common::email_of(friend),
        )
        .await;

    assert!(matches!(
        shared,
        Err(seldon::domain::sharing::SharingError::LoginRequired)
    ));
}

#[tokio::test]
async fn a_forgotten_guest_is_cleaned_up_with_everything_only_they_had() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let commands = command_handler(&pool);
    let guest = auth.start_guest("phone").await.unwrap();
    let basket = Uuid::new_v4();
    create_basket(&commands, guest.user_id, basket).await;
    let active_guest = auth.start_guest("tablet").await.unwrap();
    sqlx::query("UPDATE sessions SET last_used_at = NOW() - INTERVAL '91 days' WHERE user_id = $1")
        .bind(guest.user_id)
        .execute(&pool)
        .await
        .unwrap();

    auth.run_maintenance().await.unwrap();

    assert!(!user_exists(&pool, guest.user_id).await);
    assert!(user_exists(&pool, active_guest.user_id).await);
    let deleted: bool =
        sqlx::query_scalar("SELECT deleted_at IS NOT NULL FROM baskets WHERE id = $1")
            .bind(basket)
            .fetch_one(&pool)
            .await
            .unwrap();
    assert!(deleted);
}

struct FakeProvider {
    issuer: String,
    subject: String,
    email: Mutex<String>,
    refresh: Mutex<Result<(), OidcError>>,
}

impl FakeProvider {
    fn new(email: &str) -> Arc<Self> {
        Arc::new(Self {
            issuer: format!("https://{}.example.test/", Uuid::new_v4().simple()),
            subject: Uuid::new_v4().to_string(),
            email: Mutex::new(email.to_string()),
            refresh: Mutex::new(Ok(())),
        })
    }

    fn claims(&self) -> OidcClaims {
        OidcClaims {
            issuer: self.issuer.clone(),
            subject: self.subject.clone(),
            email: Some(self.email.lock().unwrap().clone()),
            email_verified: true,
        }
    }
}

#[async_trait]
impl OidcProvider for FakeProvider {
    fn id(&self) -> &'static str {
        "fake"
    }

    fn issuer(&self) -> &str {
        &self.issuer
    }

    async fn info(&self) -> Result<OidcProviderInfo, OidcError> {
        unimplemented!("not needed by tests")
    }

    async fn redeem(&self, _: &str, _: &str, _: &str) -> Result<OidcTokens, OidcError> {
        Ok(OidcTokens {
            claims: self.claims(),
            refresh_token: Some("refresh".to_string()),
        })
    }

    async fn refresh(&self, _: &str) -> Result<RefreshedTokens, OidcError> {
        match *self.refresh.lock().unwrap() {
            Ok(()) => Ok(RefreshedTokens {
                claims: Some(self.claims()),
                refresh_token: Some("rotated".to_string()),
            }),
            Err(OidcError::Rejected) => Err(OidcError::Rejected),
            Err(OidcError::Unavailable) => Err(OidcError::Unavailable),
        }
    }
}

fn oidc_login(device_name: &str) -> OidcLogin<'_> {
    OidcLogin {
        provider_id: "fake",
        code: "code",
        code_verifier: "verifier",
        redirect_uri: "de.dominikkuenkele.seldon://auth",
        device_name,
    }
}

fn oidc_handler(pool: &PgPool, provider: Arc<FakeProvider>) -> seldon::domain::auth::Handler {
    auth_handler_with(
        pool,
        Arc::new(InProcessChangeNotifier::new()),
        mailer(),
        vec![provider],
    )
}

#[tokio::test]
async fn an_sso_login_with_an_email_that_has_an_account_is_refused() {
    let (pool, _) = setup().await;
    let direct = register(&auth_handler(&pool), "sso").await;
    let provider = FakeProvider::new(&direct.email.to_uppercase());
    let auth = oidc_handler(&pool, provider);

    let login = auth.oidc_login(oidc_login("phone"), None).await;

    assert!(matches!(login, Err(AuthError::EmailTaken)));
    let accounts: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE lower(email) = $1")
        .bind(&direct.email)
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(accounts, 1);
}

#[tokio::test]
async fn a_known_sso_login_keeps_its_account() {
    let (pool, _) = setup().await;
    let provider = FakeProvider::new(&new_email("returning"));
    let auth = oidc_handler(&pool, provider);

    let first = auth.oidc_login(oidc_login("phone"), None).await.unwrap();
    let second = auth.oidc_login(oidc_login("laptop"), None).await.unwrap();

    assert_eq!(first.user_id, second.user_id);
    let profile = auth.profile(first.user_id).await.unwrap().unwrap();
    assert_eq!(profile.kind, UserKind::Oidc);
    assert!(profile.email_verified);
}

#[tokio::test]
async fn signing_up_with_an_sso_accounts_email_reveals_nothing() {
    let (pool, _) = setup().await;
    let email = new_email("sso-first");
    oidc_handler(&pool, FakeProvider::new(&email))
        .oidc_login(oidc_login("phone"), None)
        .await
        .unwrap();
    let auth = auth_handler(&pool);

    let registration = auth.start_registration(&email, "phone", None, None).await;

    assert!(registration.is_ok(), "answers like any other sign-up");
    assert!(mailer().warned_about_existing_account(&email));
    assert_eq!(mailer().codes_sent_to(&email), 0);
}

#[tokio::test]
async fn a_sign_up_overtaken_by_an_sso_login_is_refused_at_the_end() {
    let (pool, _) = setup().await;
    let email = new_email("race");
    let auth = auth_handler(&pool);
    let setup = start_sign_up(&auth, &email, None).await;
    oidc_handler(&pool, FakeProvider::new(&email))
        .oidc_login(oidc_login("phone"), None)
        .await
        .unwrap();

    assert!(matches!(
        auth.confirm_registration(setup.id, &totp_code(&setup.secret, 0))
            .await,
        Err(AuthError::EmailTaken)
    ));
}

#[tokio::test]
async fn changing_to_an_sso_accounts_email_reveals_nothing() {
    let (pool, _) = setup().await;
    let email = new_email("sso-owner");
    oidc_handler(&pool, FakeProvider::new(&email))
        .oidc_login(oidc_login("phone"), None)
        .await
        .unwrap();
    let auth = auth_handler(&pool);
    let user = register(&auth, "mover").await;
    let current = auth.verify_session(&user.token).await.unwrap().unwrap();

    auth.start_email_change(current, password_proof(&user, 0), &email, None)
        .await
        .unwrap();

    assert!(mailer().warned_about_existing_account(&email));
    assert_eq!(mailer().codes_sent_to(&email), 0);
}

#[tokio::test]
async fn a_provider_switching_to_a_taken_email_does_not_verify_it() {
    let (pool, _) = setup().await;
    let provider = FakeProvider::new(&new_email("before"));
    let auth = oidc_handler(&pool, provider.clone());
    let session = auth.oidc_login(oidc_login("phone"), None).await.unwrap();
    let direct = register(&auth_handler(&pool), "taken").await;

    *provider.email.lock().unwrap() = direct.email.clone();
    auth.oidc_login(oidc_login("laptop"), None).await.unwrap();

    let profile = auth.profile(session.user_id).await.unwrap().unwrap();
    assert_eq!(profile.email.as_deref(), Some(direct.email.as_str()));
    assert!(
        !profile.email_verified,
        "only one account may hold it verified"
    );
}

#[tokio::test]
async fn a_guest_signing_in_with_sso_keeps_their_data() {
    let (pool, _) = setup().await;
    let provider = FakeProvider::new(&format!("{}@example.test", Uuid::new_v4()));
    let auth = oidc_handler(&pool, provider);
    let guest = auth.start_guest("phone").await.unwrap();
    let guest_session = auth.verify_session(&guest.token).await.unwrap();

    let session = auth
        .oidc_login(oidc_login("phone"), guest_session)
        .await
        .unwrap();

    assert_eq!(session.user_id, guest.user_id);
}

#[tokio::test]
async fn a_user_removed_from_the_identity_provider_is_signed_out_by_the_daily_check() {
    let (pool, _) = setup().await;
    let provider = FakeProvider::new(&format!("{}@example.test", Uuid::new_v4()));
    let auth = oidc_handler(&pool, provider.clone());
    let session = auth.oidc_login(oidc_login("phone"), None).await.unwrap();
    let make_due = || async {
        sqlx::query(
            "UPDATE oidc_identities SET checked_at = NOW() - INTERVAL '25 hours' WHERE user_id = $1",
        )
        .bind(session.user_id)
        .execute(&pool)
        .await
        .unwrap();
    };

    *provider.refresh.lock().unwrap() = Err(OidcError::Unavailable);
    make_due().await;
    auth.run_maintenance().await.unwrap();
    assert!(
        auth.verify_session(&session.token).await.unwrap().is_some(),
        "an unreachable provider is no reason to sign anyone out"
    );

    *provider.refresh.lock().unwrap() = Err(OidcError::Rejected);
    make_due().await;
    auth.run_maintenance().await.unwrap();
    assert!(auth.verify_session(&session.token).await.unwrap().is_none());
}

#[tokio::test]
async fn an_sso_login_that_cannot_be_checked_is_signed_out_by_the_daily_check() {
    let (pool, _) = setup().await;
    let provider = FakeProvider::new(&format!("{}@example.test", Uuid::new_v4()));
    let auth = oidc_handler(&pool, provider);
    let session = auth.oidc_login(oidc_login("phone"), None).await.unwrap();
    sqlx::query(
        "UPDATE oidc_identities SET refresh_token = NULL, \
         checked_at = NOW() - INTERVAL '25 hours' WHERE user_id = $1",
    )
    .bind(session.user_id)
    .execute(&pool)
    .await
    .unwrap();

    auth.run_maintenance().await.unwrap();

    assert!(auth.verify_session(&session.token).await.unwrap().is_none());
    let recently_checked: bool = sqlx::query_scalar(
        "SELECT checked_at > NOW() - INTERVAL '1 hour' FROM oidc_identities WHERE user_id = $1",
    )
    .bind(session.user_id)
    .fetch_one(&pool)
    .await
    .unwrap();
    assert!(recently_checked, "it isn't picked up again every hour");
}

#[tokio::test]
async fn a_sign_up_failing_halfway_leaves_no_account_behind() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    sqlx::query(
        "CREATE OR REPLACE FUNCTION fail_for_broken_accounts() RETURNS trigger AS $$ \
         BEGIN \
           IF EXISTS (SELECT 1 FROM users WHERE id = NEW.user_id AND email LIKE 'broken-%') \
           THEN RAISE EXCEPTION 'storage failure'; END IF; \
           RETURN NEW; \
         END $$ LANGUAGE plpgsql",
    )
    .execute(&pool)
    .await
    .unwrap();
    sqlx::query(
        "CREATE OR REPLACE TRIGGER fail_for_broken_accounts BEFORE INSERT ON totp_credentials \
         FOR EACH ROW EXECUTE FUNCTION fail_for_broken_accounts()",
    )
    .execute(&pool)
    .await
    .unwrap();
    let email = format!("broken-{}@example.test", Uuid::new_v4());
    let setup = start_sign_up(&auth, &email, None).await;

    let confirmed = auth
        .confirm_registration(setup.id, &totp_code(&setup.secret, 0))
        .await;

    assert!(matches!(confirmed, Err(AuthError::Storage(_))));
    let leftovers: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE email = $1")
        .bind(&email)
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(leftovers, 0);
    auth.start_registration(&email, "phone", None, None)
        .await
        .unwrap();
    assert!(
        !mailer().warned_about_existing_account(&email),
        "the email stays free"
    );
}

fn reset<'a>(
    reset_id: Uuid,
    email_code: &'a str,
    second_factor: &'a str,
) -> PasswordResetCompletion<'a> {
    PasswordResetCompletion {
        reset_id,
        email_code,
        second_factor,
        new_password: Some("a brand new passphrase"),
        device_name: "phone",
    }
}

#[tokio::test]
async fn a_password_reset_needs_the_emailed_code_and_a_second_factor() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "forgetful").await;
    let reset_id = auth.start_password_reset(&user.email, None).await.unwrap();
    let email_code = mailer().last_code_for(&user.email).unwrap();

    assert!(matches!(
        auth.complete_password_reset(reset(reset_id, &email_code, "123456"), None)
            .await,
        Err(AuthError::InvalidCode)
    ));
    assert!(matches!(
        auth.complete_password_reset(reset(reset_id, "000000", &user.recovery_codes[0]), None)
            .await,
        Err(AuthError::InvalidCode)
    ));
    let session = auth
        .complete_password_reset(reset(reset_id, &email_code, &user.recovery_codes[0]), None)
        .await
        .unwrap();

    assert_eq!(session.user_id, user.user_id);
    assert!(auth.verify_session(&user.token).await.unwrap().is_none());
    assert!(matches!(
        auth.login(&user.email, PASSWORD, "laptop", None).await,
        Err(AuthError::InvalidCredentials)
    ));
    assert!(
        auth.login(&user.email, "a brand new passphrase", "laptop", None)
            .await
            .is_ok()
    );
}

#[tokio::test]
async fn a_reset_for_an_unknown_email_looks_the_same_but_sends_nothing() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let email = new_email("nobody");

    let reset_id = auth.start_password_reset(&email, None).await;

    assert!(reset_id.is_ok());
    assert_eq!(mailer().codes_sent_to(&email), 0);
    assert!(matches!(
        auth.complete_password_reset(reset(reset_id.unwrap(), "000000", "123456"), None)
            .await,
        Err(AuthError::InvalidCode)
    ));
}

#[tokio::test]
async fn guessing_reset_codes_is_cut_off_after_a_few_tries() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "reset-guess").await;
    let reset_id = auth.start_password_reset(&user.email, None).await.unwrap();

    for _ in 0..5 {
        let _ = auth
            .complete_password_reset(reset(reset_id, "000000", "123456"), None)
            .await;
    }

    let email_code = mailer().last_code_for(&user.email).unwrap();
    assert!(matches!(
        auth.complete_password_reset(reset(reset_id, &email_code, &user.recovery_codes[0]), None)
            .await,
        Err(AuthError::ExpiredStep)
    ));
}

#[tokio::test]
async fn an_email_change_needs_proof_and_the_code_sent_to_the_new_address() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "mover").await;
    let other = auth
        .complete_login(
            auth.login(&user.email, PASSWORD, "tablet", None)
                .await
                .unwrap(),
            &user.recovery_codes[0],
        )
        .await
        .unwrap();
    let current = auth.verify_session(&user.token).await.unwrap().unwrap();
    let new_address = new_email("moved");

    let change_id = auth
        .start_email_change(current, password_proof(&user, 1), &new_address, None)
        .await
        .unwrap();
    assert!(matches!(
        auth.confirm_email_change(current, change_id, "000000")
            .await,
        Err(AuthError::InvalidCode)
    ));
    let code = mailer().last_code_for(&new_address).unwrap();
    auth.confirm_email_change(current, change_id, &code)
        .await
        .unwrap();

    let profile = auth.profile(user.user_id).await.unwrap().unwrap();
    assert_eq!(profile.email.as_deref(), Some(new_address.as_str()));
    assert!(mailer().told_email_changed(&user.email));
    assert!(auth.verify_session(&other.token).await.unwrap().is_none());
    assert!(matches!(
        auth.login(&user.email, PASSWORD, "laptop", None).await,
        Err(AuthError::InvalidCredentials)
    ));
    assert!(
        auth.login(&new_address, PASSWORD, "laptop", None)
            .await
            .is_ok()
    );
}

#[tokio::test]
async fn changing_to_a_taken_email_reveals_nothing() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "copycat").await;
    let taken = register(&auth, "original").await;
    let current = auth.verify_session(&user.token).await.unwrap().unwrap();
    let codes_before = mailer().codes_sent_to(&taken.email);

    let change_id = auth
        .start_email_change(current, password_proof(&user, 0), &taken.email, None)
        .await
        .unwrap();

    assert_eq!(mailer().codes_sent_to(&taken.email), codes_before);
    assert!(mailer().warned_about_existing_account(&taken.email));
    assert!(matches!(
        auth.confirm_email_change(current, change_id, "000000")
            .await,
        Err(AuthError::InvalidCode)
    ));
}

#[tokio::test]
async fn deleting_an_account_removes_it_and_leaves_shared_baskets_to_the_others() {
    let (pool, friend) = setup().await;
    let auth = auth_handler(&pool);
    let commands = command_handler(&pool);
    let user = register(&auth, "leaving").await;
    let (own, shared) = (Uuid::new_v4(), Uuid::new_v4());
    create_basket(&commands, user.user_id, own).await;
    create_basket(&commands, user.user_id, shared).await;
    sharing_handler(&pool)
        .add(
            user.user_id,
            SharedEntity::Basket(shared),
            &common::email_of(friend),
        )
        .await
        .unwrap();
    let current = auth.verify_session(&user.token).await.unwrap().unwrap();

    auth.delete_account(current, Some(password_proof(&user, 0)))
        .await
        .unwrap();

    assert!(!user_exists(&pool, user.user_id).await);
    assert!(auth.verify_session(&user.token).await.unwrap().is_none());
    assert_eq!(visible_baskets(&pool, friend).await, vec![shared]);
    let own_deleted: bool =
        sqlx::query_scalar("SELECT deleted_at IS NOT NULL FROM baskets WHERE id = $1")
            .bind(own)
            .fetch_one(&pool)
            .await
            .unwrap();
    assert!(own_deleted);
}

#[tokio::test]
async fn a_direct_account_is_only_deleted_with_proof() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let user = register(&auth, "careful").await;
    let current = auth.verify_session(&user.token).await.unwrap().unwrap();

    assert!(matches!(
        auth.delete_account(current, None).await,
        Err(AuthError::NotAllowed)
    ));
    assert!(user_exists(&pool, user.user_id).await);
}

#[tokio::test]
async fn an_sso_account_is_deleted_without_a_password() {
    let (pool, _) = setup().await;
    let provider = FakeProvider::new(&format!("{}@example.test", Uuid::new_v4()));
    let auth = oidc_handler(&pool, provider);
    let session = auth.oidc_login(oidc_login("phone"), None).await.unwrap();
    let current = auth.verify_session(&session.token).await.unwrap().unwrap();

    auth.delete_account(current, None).await.unwrap();

    assert!(!user_exists(&pool, session.user_id).await);
}

#[tokio::test]
async fn abandoned_passkey_ceremonies_are_cleaned_up() {
    let (pool, _) = setup().await;
    let auth = auth_handler(&pool);
    let ceremony = Uuid::new_v4();
    sqlx::query(
        "INSERT INTO passkey_ceremonies (id, state, expires_at) \
         VALUES ($1, '{}', NOW() - INTERVAL '1 minute')",
    )
    .bind(ceremony)
    .execute(&pool)
    .await
    .unwrap();

    auth.run_maintenance().await.unwrap();

    let left: bool =
        sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM passkey_ceremonies WHERE id = $1)")
            .bind(ceremony)
            .fetch_one(&pool)
            .await
            .unwrap();
    assert!(!left);
}
