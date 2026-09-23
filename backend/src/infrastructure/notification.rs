use std::{
    collections::HashMap,
    sync::{Arc, Mutex},
};

use async_trait::async_trait;
use tokio::sync::broadcast::{self, error::RecvError};
use uuid::Uuid;

use crate::domain::notification::{ChangeNotifier, ChangeSubscription};

/// Only a notification is sent, never data, so a small buffer suffices: a
/// subscriber that falls behind just sees one "changed".
const CHANNEL_CAPACITY: usize = 16;

/// Per-user broadcast within this process. Only reaches clients connected to
/// the same backend instance; running several instances would need a shared
/// channel (e.g. Postgres LISTEN/NOTIFY) behind the same port.
#[derive(Default)]
pub struct InProcessChangeNotifier {
    channels: Arc<Mutex<HashMap<Uuid, broadcast::Sender<()>>>>,
}

impl InProcessChangeNotifier {
    pub fn new() -> Self {
        Self::default()
    }
}

impl ChangeNotifier for InProcessChangeNotifier {
    fn publish(&self, user_id: Uuid) {
        let mut channels = self.channels.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(sender) = channels.get(&user_id)
            && sender.send(()).is_err()
        {
            // No subscribers left.
            channels.remove(&user_id);
        }
    }

    fn subscribe(&self, user_id: Uuid) -> Box<dyn ChangeSubscription> {
        let mut channels = self.channels.lock().unwrap_or_else(|e| e.into_inner());
        channels.retain(|_, sender| sender.receiver_count() > 0);
        let receiver = channels
            .entry(user_id)
            .or_insert_with(|| broadcast::channel(CHANNEL_CAPACITY).0)
            .subscribe();
        Box::new(BroadcastSubscription { receiver })
    }
}

struct BroadcastSubscription {
    receiver: broadcast::Receiver<()>,
}

#[async_trait]
impl ChangeSubscription for BroadcastSubscription {
    async fn changed(&mut self) -> bool {
        match self.receiver.recv().await {
            Ok(()) | Err(RecvError::Lagged(_)) => true,
            Err(RecvError::Closed) => false,
        }
    }
}

#[cfg(test)]
mod tests {
    use std::time::Duration;

    use super::*;

    async fn receives(subscription: &mut Box<dyn ChangeSubscription>) -> bool {
        tokio::time::timeout(Duration::from_millis(50), subscription.changed())
            .await
            .unwrap_or(false)
    }

    #[tokio::test]
    async fn delivers_only_to_the_same_user() {
        let notifier = InProcessChangeNotifier::new();
        let (alice, bob) = (Uuid::new_v4(), Uuid::new_v4());
        let mut alice_device_1 = notifier.subscribe(alice);
        let mut alice_device_2 = notifier.subscribe(alice);
        let mut bob_device = notifier.subscribe(bob);

        notifier.publish(alice);

        assert!(receives(&mut alice_device_1).await);
        assert!(receives(&mut alice_device_2).await);
        assert!(!receives(&mut bob_device).await);
    }

    #[tokio::test]
    async fn lagged_subscriber_still_sees_a_change() {
        let notifier = InProcessChangeNotifier::new();
        let user = Uuid::new_v4();
        let mut subscription = notifier.subscribe(user);

        for _ in 0..CHANNEL_CAPACITY * 2 {
            notifier.publish(user);
        }

        assert!(receives(&mut subscription).await);
    }

    #[tokio::test]
    async fn publishing_without_subscribers_drops_the_channel() {
        let notifier = InProcessChangeNotifier::new();
        let user = Uuid::new_v4();
        drop(notifier.subscribe(user));

        notifier.publish(user);

        assert!(notifier.channels.lock().unwrap().is_empty());
    }
}
