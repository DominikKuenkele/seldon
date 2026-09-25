use async_trait::async_trait;
use uuid::Uuid;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UserEvent {
    DataChanged,
    ProfileChanged,
    SessionsChanged,
    /// Events were dropped for a slow subscriber, so it should refresh everything.
    Missed,
}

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
