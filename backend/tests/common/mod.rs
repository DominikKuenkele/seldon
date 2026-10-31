// Not every test binary uses every helper.
#![allow(dead_code)]
#![allow(clippy::unwrap_used)]

use std::sync::{Arc, Mutex};

use seldon::domain::auth::{MailError, Mailer, OidcProvider, Proof};
use seldon::domain::notification::{ChangeNotifier, ChangeSubscription};
use seldon::domain::{account, auth, command, debug, item, sharing};
use seldon::entities::command::{Command, CommandOutcome};
use seldon::entities::membership::SharedEntity;
use seldon::entities::user::SessionUser;
use seldon::entities::{auth::AuthenticatorSetup, notification::UserEvent};
use seldon::infrastructure::notification::InProcessChangeNotifier;
use seldon::infrastructure::postgres::{
    PgAuthRepository, PgCommandRepository, PgItemRepository, PgOrderingInsightsRepository,
};
use seldon::libs::text::canonical_name;
use sqlx::PgPool;
use uuid::Uuid;

const DEFAULT_TEST_DATABASE_URL: &str = "postgres://seldon:seldon@localhost:5433/seldon";

pub async fn setup() -> (PgPool, Uuid) {
    let database_url = std::env::var("TEST_DATABASE_URL")
        .unwrap_or_else(|_| DEFAULT_TEST_DATABASE_URL.to_string());

    let pool = seldon::infrastructure::postgres::connect(&seldon::config::Postgres {
        database_url,
        max_connections: 5,
    })
    .await
    .expect("failed to connect to test database");

    let user_id = Uuid::new_v4();
    sqlx::query(
        "INSERT INTO users (id, kind, email, email_verified) VALUES ($1, 'direct', $2, TRUE)",
    )
    .bind(user_id)
    .bind(email_of(user_id))
    .execute(&pool)
    .await
    .expect("failed to insert test user");

    (pool, user_id)
}

pub const TEST_DECAY_RATE: f64 = 1.0;

pub fn command_handler(pool: &PgPool) -> command::Handler {
    command_handler_with(pool, Arc::new(InProcessChangeNotifier::new()))
}

pub fn command_handler_with(pool: &PgPool, notifier: Arc<dyn ChangeNotifier>) -> command::Handler {
    command::Handler::new(
        Arc::new(PgCommandRepository::new(pool.clone())),
        notifier,
        TEST_DECAY_RATE,
    )
}

#[derive(Default)]
pub struct RecordingNotifier {
    pub events: Mutex<Vec<(Uuid, UserEvent)>>,
}

impl RecordingNotifier {
    /// Users notified of data changes.
    pub fn published(&self) -> Vec<Uuid> {
        self.events_of(UserEvent::DataChanged)
    }

    pub fn events_of(&self, kind: UserEvent) -> Vec<Uuid> {
        self.events
            .lock()
            .unwrap()
            .iter()
            .filter(|(_, event)| *event == kind)
            .map(|(user_id, _)| *user_id)
            .collect()
    }

    pub fn clear(&self) {
        self.events.lock().unwrap().clear();
    }
}

impl ChangeNotifier for RecordingNotifier {
    fn publish(&self, user_id: Uuid, event: UserEvent) -> usize {
        self.events.lock().unwrap().push((user_id, event));
        0
    }

    fn subscribe(&self, _user_id: Uuid) -> Box<dyn ChangeSubscription> {
        unimplemented!("not needed by tests")
    }
}

pub fn item_handler(pool: &PgPool) -> item::Handler {
    item::Handler::new(
        Arc::new(PgItemRepository::new(pool.clone())),
        (&seldon::config::Recommendations::default()).into(),
    )
}

pub fn debug_handler(pool: &PgPool) -> debug::Handler {
    debug::Handler::new(
        Arc::new(PgOrderingInsightsRepository::new(pool.clone())),
        TEST_DECAY_RATE,
    )
}

pub fn sharing_handler(pool: &PgPool) -> sharing::Handler {
    sharing_handler_with(pool, Arc::new(InProcessChangeNotifier::new()))
}

pub fn sharing_handler_with(pool: &PgPool, notifier: Arc<dyn ChangeNotifier>) -> sharing::Handler {
    sharing::Handler::new(Arc::new(PgCommandRepository::new(pool.clone())), notifier)
}

pub fn email_of(user_id: Uuid) -> String {
    format!("{user_id}@example.test")
}

pub async fn share(pool: &PgPool, entity: SharedEntity, member: Uuid, new_member: Uuid) {
    sharing_handler(pool)
        .add(member, entity, &email_of(new_member))
        .await
        .expect("sharing must succeed");
}

pub async fn basket_version(pool: &PgPool, basket_id: Uuid) -> i64 {
    sqlx::query_scalar("SELECT version FROM baskets WHERE id = $1")
        .bind(basket_id)
        .fetch_one(pool)
        .await
        .unwrap()
}

pub async fn precedences(pool: &PgPool, user_id: Uuid, shop_id: Uuid) -> Vec<(Uuid, Uuid, f64)> {
    let graph = debug_handler(pool)
        .shop_graph(user_id, shop_id)
        .await
        .unwrap()
        .unwrap();
    let mut precedences: Vec<_> = graph
        .edges
        .iter()
        .map(|edge| (edge.before_item_id, edge.after_item_id, edge.weight))
        .collect();
    precedences.sort_by_key(|&(before, after, _)| (before, after));
    precedences
}

#[derive(Default)]
pub struct RecordingMailer {
    sent: Mutex<Vec<(String, Option<String>)>>,
    email_change_notices: Mutex<Vec<String>>,
}

impl RecordingMailer {
    pub fn last_code_for(&self, email: &str) -> Option<String> {
        self.sent
            .lock()
            .unwrap()
            .iter()
            .rev()
            .filter(|(to, _)| to == email)
            .find_map(|(_, code)| code.clone())
    }

    pub fn codes_sent_to(&self, email: &str) -> usize {
        self.sent
            .lock()
            .unwrap()
            .iter()
            .filter(|(to, code)| to == email && code.is_some())
            .count()
    }

    pub fn warned_about_existing_account(&self, email: &str) -> bool {
        self.sent
            .lock()
            .unwrap()
            .iter()
            .any(|(to, code)| to == email && code.is_none())
    }

    pub fn told_email_changed(&self, email: &str) -> bool {
        self.email_change_notices
            .lock()
            .unwrap()
            .iter()
            .any(|to| to == email)
    }

    fn record(&self, to: &str, code: Option<&str>) {
        self.sent
            .lock()
            .unwrap()
            .push((to.to_string(), code.map(str::to_string)));
    }
}

#[async_trait::async_trait]
impl Mailer for RecordingMailer {
    async fn send_signup_code(
        &self,
        to: &str,
        code: &str,
        _language: Option<&str>,
    ) -> Result<(), MailError> {
        self.record(to, Some(code));
        Ok(())
    }

    async fn send_account_exists(
        &self,
        to: &str,
        _language: Option<&str>,
    ) -> Result<(), MailError> {
        self.record(to, None);
        Ok(())
    }

    async fn send_password_reset_code(
        &self,
        to: &str,
        code: &str,
        _language: Option<&str>,
    ) -> Result<(), MailError> {
        self.record(to, Some(code));
        Ok(())
    }

    async fn send_email_change_code(
        &self,
        to: &str,
        code: &str,
        _language: Option<&str>,
    ) -> Result<(), MailError> {
        self.record(to, Some(code));
        Ok(())
    }

    async fn send_email_changed(&self, to: &str, _language: Option<&str>) -> Result<(), MailError> {
        self.email_change_notices
            .lock()
            .unwrap()
            .push(to.to_string());
        Ok(())
    }
}

pub fn mailer() -> Arc<RecordingMailer> {
    static MAILER: std::sync::OnceLock<Arc<RecordingMailer>> = std::sync::OnceLock::new();
    MAILER.get_or_init(Default::default).clone()
}

pub const TEST_REFRESH_TOKEN_KEY: [u8; 32] = [7; 32];

pub fn auth_handler(pool: &PgPool) -> auth::Handler {
    auth_handler_with(
        pool,
        Arc::new(InProcessChangeNotifier::new()),
        mailer(),
        Vec::new(),
    )
}

pub fn auth_handler_with(
    pool: &PgPool,
    notifier: Arc<dyn ChangeNotifier>,
    mailer: Arc<dyn Mailer>,
    oidc_providers: Vec<Arc<dyn OidcProvider>>,
) -> auth::Handler {
    let commands = Arc::new(PgCommandRepository::new(pool.clone()));
    let sharing = Arc::new(sharing::Handler::new(commands.clone(), notifier.clone()));
    let accounts = Arc::new(account::Handler::new(commands, sharing, notifier.clone()));
    auth::Handler::new(
        Arc::new(PgAuthRepository::new(pool.clone(), &TEST_REFRESH_TOKEN_KEY).unwrap()),
        mailer,
        oidc_providers,
        Arc::new(test_webauthn()),
        accounts,
        notifier,
    )
}

pub const WEB_ORIGIN: &str = "http://localhost:8080";

pub fn test_webauthn() -> webauthn_rs::Webauthn {
    webauthn_rs::WebauthnBuilder::new("localhost", &WEB_ORIGIN.parse().unwrap())
        .unwrap()
        .build()
        .unwrap()
}

pub fn totp_code(secret: &str, steps_ahead: u64) -> String {
    let secret = base32::decode(base32::Alphabet::Rfc4648 { padding: false }, secret).unwrap();
    let totp = totp_rs::Builder::new()
        .with_secret(secret.as_slice())
        .build()
        .unwrap();
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_secs();
    totp.generate(now + steps_ahead * 30).to_string()
}

pub struct RegisteredUser {
    pub user_id: Uuid,
    pub email: String,
    pub password: String,
    pub token: String,
    pub secret: String,
    pub recovery_codes: Vec<String>,
}

pub const PASSWORD: &str = "correct horse battery";

pub fn new_email(name: &str) -> String {
    format!("{name}-{}@example.test", Uuid::new_v4().simple())
}

/// Up to the authenticator setup, with the code from the shared test mailer.
pub async fn start_sign_up(
    auth: &auth::Handler,
    email: &str,
    guest: Option<SessionUser>,
) -> AuthenticatorSetup {
    let registration = auth
        .start_registration(email, "test device", guest, None)
        .await
        .expect("registration must start");
    let code = mailer().last_code_for(email).expect("a code must be sent");
    auth.confirm_registration_email(registration, &code, Some(PASSWORD))
        .await
        .expect("the emailed code must be accepted");
    auth.start_registration_authenticator(registration)
        .await
        .expect("a password account may use an authenticator app")
}

pub fn password_proof(user: &RegisteredUser, recovery_code: usize) -> Proof<'_> {
    Proof::Password {
        password: &user.password,
        code: &user.recovery_codes[recovery_code],
    }
}

pub async fn register(auth: &auth::Handler, name: &str) -> RegisteredUser {
    let email = new_email(name);
    let setup = start_sign_up(auth, &email, None).await;
    let registered = auth
        .confirm_registration(setup.id, &totp_code(&setup.secret, 0))
        .await
        .expect("registration must complete");
    RegisteredUser {
        user_id: registered.session.user_id,
        email,
        password: PASSWORD.to_string(),
        token: registered.session.token,
        secret: setup.secret,
        recovery_codes: registered.recovery_codes,
    }
}

pub async fn execute(
    handler: &command::Handler,
    user_id: Uuid,
    command: Command,
) -> CommandOutcome {
    handler
        .execute(user_id, Uuid::new_v4(), &command)
        .await
        .unwrap()
}

pub async fn create_basket(handler: &command::Handler, user_id: Uuid, basket_id: Uuid) {
    let outcome = execute(
        handler,
        user_id,
        Command::CreateBasket {
            basket_id,
            name: "Groceries".to_string(),
        },
    )
    .await;
    assert_eq!(
        outcome,
        CommandOutcome::Accepted,
        "CreateBasket must be accepted"
    );
}

pub async fn create_shop(handler: &command::Handler, user_id: Uuid, shop_id: Uuid) {
    let outcome = execute(
        handler,
        user_id,
        Command::CreateShop {
            shop_id,
            name: "Corner Store".to_string(),
        },
    )
    .await;
    assert_eq!(
        outcome,
        CommandOutcome::Accepted,
        "CreateShop must be accepted"
    );
}

pub async fn add_item(
    handler: &command::Handler,
    user_id: Uuid,
    basket_id: Uuid,
    basket_item_id: Uuid,
    name: &str,
    expected_basket_version: i64,
) {
    let outcome = execute(
        handler,
        user_id,
        Command::AddBasketItem {
            basket_id,
            basket_item_id,
            item_name: name.to_string(),
            amount: String::new(),
            expected_basket_version,
        },
    )
    .await;
    assert_eq!(
        outcome,
        CommandOutcome::Accepted,
        "AddBasketItem must be accepted"
    );
}

pub async fn consume(
    handler: &command::Handler,
    user_id: Uuid,
    basket_id: Uuid,
    basket_item_id: Uuid,
    shop_id: Uuid,
    expected_basket_version: i64,
) {
    consume_at(
        handler,
        user_id,
        basket_id,
        basket_item_id,
        shop_id,
        expected_basket_version,
        0,
    )
    .await;
}

pub async fn consume_at(
    handler: &command::Handler,
    user_id: Uuid,
    basket_id: Uuid,
    basket_item_id: Uuid,
    shop_id: Uuid,
    expected_basket_version: i64,
    consumed_at_ms: i64,
) {
    let outcome = execute(
        handler,
        user_id,
        Command::ConsumeBasketItem {
            basket_id,
            basket_item_id,
            shop_id,
            expected_basket_version,
            consumed_at_ms,
        },
    )
    .await;
    assert_eq!(
        outcome,
        CommandOutcome::Accepted,
        "ConsumeBasketItem must be accepted"
    );
}

pub async fn item_id_for(pool: &PgPool, name: &str) -> Uuid {
    sqlx::query_scalar("SELECT id FROM items WHERE canonical_name = $1")
        .bind(canonical_name(name))
        .fetch_one(pool)
        .await
        .unwrap()
}

pub async fn shop_order(pool: &PgPool, shop_id: Uuid) -> Vec<(Uuid, i32)> {
    let order: Option<sqlx::types::Json<Vec<Uuid>>> = sqlx::query_scalar(
        "SELECT snapshot -> 'ordered_canonical_item_ids' FROM sync_changes \
         WHERE entity_type = 'shop' AND entity_id = $1 AND operation = 'upsert' \
         ORDER BY cursor DESC LIMIT 1",
    )
    .bind(shop_id)
    .fetch_optional(pool)
    .await
    .unwrap();
    order
        .map(|order| order.0)
        .unwrap_or_default()
        .into_iter()
        .enumerate()
        .map(|(position, item_id)| (item_id, i32::try_from(position).unwrap()))
        .collect()
}

pub fn test_config() -> seldon::config::Config {
    use base64::Engine;
    seldon::config::Config {
        application: seldon::config::Application {
            port: 0,
            web_origins: vec!["http://localhost:8080".to_string()],
        },
        postgres: seldon::config::Postgres {
            database_url: String::new(),
            max_connections: 5,
        },
        tracing: seldon::config::Tracing {
            level: "info".to_string(),
            format: "compact".to_string(),
            target: false,
            otlp_endpoint: None,
            environment: None,
            trace_sample_ratio: 1.0,
        },
        legal: seldon::config::Legal::default(),
        clients: seldon::config::Clients::default(),
        recommendations: seldon::config::Recommendations::default(),
        ordering: seldon::config::Ordering {
            half_life_trips: None,
        },
        auth: seldon::config::Auth {
            refresh_token_key: base64::engine::general_purpose::STANDARD
                .encode(TEST_REFRESH_TOKEN_KEY),
            requests_per_minute: 1000,
            oidc_providers: Vec::new(),
            passkeys: seldon::config::Passkeys {
                rp_id: "localhost".to_string(),
                rp_name: "Seldon (test)".to_string(),
                origins: vec![WEB_ORIGIN.to_string()],
                android_apps: Vec::new(),
            },
        },
        smtp: seldon::config::Smtp {
            host: "localhost".to_string(),
            port: 1,
            security: seldon::config::SmtpSecurity::None,
            username: None,
            password: None,
            from: "Seldon <seldon@example.test>".to_string(),
        },
    }
}

pub fn di(pool: PgPool) -> seldon::di::DIContainer {
    di_with(pool, test_config(), mailer())
}

pub fn di_with(
    pool: PgPool,
    config: seldon::config::Config,
    mailer: Arc<dyn Mailer>,
) -> seldon::di::DIContainer {
    seldon::di::DIContainer::with_parts(config, pool, mailer, Vec::new()).unwrap()
}

pub fn router(pool: PgPool) -> axum::Router {
    seldon::webserver::router(&di(pool))
}
