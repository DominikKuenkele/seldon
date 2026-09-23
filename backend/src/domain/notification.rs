use async_trait::async_trait;
use uuid::Uuid;

/// Tells a user's connected clients that their change log moved, so they
/// pull. Carries no data: pulling stays the only way changes reach a client,
/// which makes a lost notification harmless.
pub trait ChangeNotifier: Send + Sync {
    fn publish(&self, user_id: Uuid);
    fn subscribe(&self, user_id: Uuid) -> Box<dyn ChangeSubscription>;
}

#[async_trait]
pub trait ChangeSubscription: Send {
    /// Waits for the next change; `false` once the subscription is closed.
    async fn changed(&mut self) -> bool;
}
