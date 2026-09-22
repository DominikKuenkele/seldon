use bcrypt::{DEFAULT_COST, hash, verify};
use sqlx::PgPool;
use uuid::Uuid;

pub struct Handler {
    pool: PgPool,
    session_ttl_seconds: i64,
}

#[derive(Debug)]
pub enum AuthError {
    InvalidCredentials,
    UserAlreadyExists,
    Database(sqlx::Error),
    Password(bcrypt::BcryptError),
}

impl From<sqlx::Error> for AuthError {
    fn from(error: sqlx::Error) -> Self {
        Self::Database(error)
    }
}

impl std::fmt::Display for AuthError {
    fn fmt(&self, formatter: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::InvalidCredentials => write!(formatter, "Invalid email or password"),
            Self::UserAlreadyExists => write!(formatter, "User already exists"),
            Self::Database(_) => write!(formatter, "Authentication storage failure"),
            Self::Password(_) => write!(formatter, "Password processing failure"),
        }
    }
}

impl Handler {
    pub fn new(pool: PgPool, session_ttl_seconds: i64) -> Self {
        Self {
            pool,
            session_ttl_seconds,
        }
    }

    pub async fn register(&self, email: &str, password: &str) -> Result<String, AuthError> {
        let password_hash = hash(password, DEFAULT_COST).map_err(AuthError::Password)?;
        let user_id = Uuid::new_v4();
        let inserted = sqlx::query("INSERT INTO users (id, email, password_hash) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING")
            .bind(user_id)
            .bind(email.trim().to_lowercase())
            .bind(password_hash)
            .execute(&self.pool)
            .await?;
        if inserted.rows_affected() == 0 {
            return Err(AuthError::UserAlreadyExists);
        }
        self.create_session(user_id).await
    }

    pub async fn login(&self, email: &str, password: &str) -> Result<String, AuthError> {
        let user: Option<(Uuid, String)> =
            sqlx::query_as("SELECT id, password_hash FROM users WHERE email = $1")
                .bind(email.trim().to_lowercase())
                .fetch_optional(&self.pool)
                .await?;
        let (user_id, password_hash) = user.ok_or(AuthError::InvalidCredentials)?;
        if !verify(password, &password_hash).map_err(AuthError::Password)? {
            return Err(AuthError::InvalidCredentials);
        }
        self.create_session(user_id).await
    }

    pub async fn verify_session(&self, session_id: &str) -> Result<Option<Uuid>, AuthError> {
        let user_id: Option<Uuid> = sqlx::query_scalar(
            "DELETE FROM sessions WHERE id = $1 AND expires_at <= NOW() RETURNING user_id",
        )
        .bind(session_id)
        .fetch_optional(&self.pool)
        .await?;
        if user_id.is_some() {
            return Ok(None);
        }
        Ok(
            sqlx::query_scalar("SELECT user_id FROM sessions WHERE id = $1 AND expires_at > NOW()")
                .bind(session_id)
                .fetch_optional(&self.pool)
                .await?,
        )
    }

    pub async fn logout(&self, session_id: &str) -> Result<bool, AuthError> {
        Ok(sqlx::query("DELETE FROM sessions WHERE id = $1")
            .bind(session_id)
            .execute(&self.pool)
            .await?
            .rows_affected()
            == 1)
    }

    async fn create_session(&self, user_id: Uuid) -> Result<String, AuthError> {
        let session_id = Uuid::new_v4().to_string();
        sqlx::query("INSERT INTO sessions (id, user_id, expires_at) VALUES ($1, $2, NOW() + ($3 * INTERVAL '1 second'))")
            .bind(&session_id)
            .bind(user_id)
            .bind(self.session_ttl_seconds)
            .execute(&self.pool)
            .await?;
        Ok(session_id)
    }
}
