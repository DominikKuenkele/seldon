use crate::entities::notification::UserEvent;
use async_trait::async_trait;
use uuid::Uuid;

/// Carries no data: pulls and profile fetches stay the only data paths, so a
/// lost event is harmless.
pub trait ChangeNotifier: Send + Sync {
    /// The number of open connections that received it.
    fn publish(&self, user_id: Uuid, event: UserEvent) -> usize;
    fn subscribe(&self, user_id: Uuid) -> Box<dyn ChangeSubscription>;
}

/// Records on the current span how far the event reached, for changes that
/// don't arrive on another device.
pub fn publish_to(
    notifier: &dyn ChangeNotifier,
    recipients: impl IntoIterator<Item = Uuid>,
    event: UserEvent,
) {
    let (mut users, mut devices) = (0, 0);
    for recipient in recipients {
        users += 1;
        devices += notifier.publish(recipient, event);
    }
    let span = tracing::Span::current();
    span.record("notified_users", users);
    span.record("notified_devices", devices);
}

#[async_trait]
pub trait ChangeSubscription: Send {
    /// `None` once the subscription is closed.
    async fn next(&mut self) -> Option<UserEvent>;
}
