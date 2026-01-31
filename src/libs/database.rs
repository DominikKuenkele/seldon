use crate::config::config;

pub async fn new(
    db_config: &config::Database,
) -> Result<mongodb::Database, Box<dyn std::error::Error>> {
    let connection_string = format!(
        "mongodb://{}:{}@{}:{}/",
        db_config.user, db_config.password, db_config.host, db_config.port
    );
    let client = mongodb::Client::with_uri_str(connection_string).await?;
    client.list_database_names().await?;

    let database = client.database(&db_config.database);
    Ok(database)
}
