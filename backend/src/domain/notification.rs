use crate::entities::notification::UserEvent;
use async_trait::async_trait;
use uuid::Uuid;

/// Carries no data: pulls and profile fetches stay the only data paths, so a
/// lost event is harmless.
pub trait ChangeNotifier: Send + Sync {
    fn publish(&self, user_id: Uuid, event: UserEvent);
    fn subscribe(&self, user_id: Uuid) -> Box<dyn ChangeSubscription>;
}

#[async_trait]
pub trait ChangeSubscription: Send {
    /// `None` once the subscription is closed.
    async fn next(&mut self) -> Option<UserEvent>;
}
