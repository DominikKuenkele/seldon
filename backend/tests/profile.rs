mod common;

use common::{auth_handler, setup};
use shopping::domain::auth::AuthError;

#[tokio::test]
async fn language_follows_the_device_until_set() {
    let (pool, user_id) = setup().await;
    let auth = auth_handler(&pool);
    let language = || async { auth.profile(user_id).await.unwrap().unwrap().language };

    assert_eq!(language().await, None);

    auth.set_language(user_id, Some("de")).await.unwrap();
    assert_eq!(language().await.as_deref(), Some("de"));

    auth.set_language(user_id, None).await.unwrap();
    assert_eq!(language().await, None);
}

#[tokio::test]
async fn invalid_language_is_rejected_without_change() {
    let (pool, user_id) = setup().await;
    let auth = auth_handler(&pool);
    auth.set_language(user_id, Some("de")).await.unwrap();

    assert!(matches!(
        auth.set_language(user_id, Some("german")).await,
        Err(AuthError::InvalidLanguage)
    ));
    assert_eq!(
        auth.profile(user_id)
            .await
            .unwrap()
            .unwrap()
            .language
            .as_deref(),
        Some("de")
    );
}

#[tokio::test]
async fn changing_the_language_notifies_the_users_devices() {
    let (pool, user_id) = setup().await;
    let notifier = std::sync::Arc::new(common::RecordingNotifier::default());
    let auth = common::auth_handler_with(
        &pool,
        notifier.clone(),
        std::sync::Arc::new(common::RecordingMailer::default()),
        Vec::new(),
    );

    auth.set_language(user_id, Some("de")).await.unwrap();
    let _ = auth.set_language(user_id, Some("german")).await;

    assert_eq!(
        notifier.events_of(shopping::domain::notification::UserEvent::ProfileChanged),
        vec![user_id],
        "only the successful change notifies"
    );
}
