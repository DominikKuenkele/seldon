use async_trait::async_trait;
use uuid::Uuid;

/// Carries no data: pulls stay the only data path, so a lost notification is
/// harmless.
pub trait ChangeNotifier: Send + Sync {
    fn publish(&self, user_id: Uuid);
    fn subscribe(&self, user_id: Uuid) -> Box<dyn ChangeSubscription>;
}

#[async_trait]
pub trait ChangeSubscription: Send {
    async fn changed(&mut self) -> bool;
}
