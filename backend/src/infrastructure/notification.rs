use std::{
    collections::HashMap,
    sync::{Arc, Mutex, PoisonError},
};

use async_trait::async_trait;
use tokio::sync::broadcast::{self, error::RecvError};
use uuid::Uuid;

use crate::domain::notification::{ChangeNotifier, ChangeSubscription};
use crate::entities::notification::UserEvent;

/// Only a poke, never data, so a lagging subscriber losing some is harmless.
const CHANNEL_CAPACITY: usize = 16;

/// Only reaches clients of this process; several instances would need e.g.
/// Postgres LISTEN/NOTIFY.
#[derive(Default)]
pub struct InProcessChangeNotifier {
    channels: Arc<Mutex<HashMap<Uuid, broadcast::Sender<UserEvent>>>>,
}

impl InProcessChangeNotifier {
    pub fn new() -> Self {
        Self::default()
    }
}

impl ChangeNotifier for InProcessChangeNotifier {
    fn publish(&self, user_id: Uuid, event: UserEvent) -> usize {
        let mut channels = self.channels.lock().unwrap_or_else(PoisonError::into_inner);
        let Some(sender) = channels.get(&user_id) else {
            return 0;
        };
        sender.send(event).unwrap_or_else(|_| {
            channels.remove(&user_id);
            0
        })
    }

    fn subscribe(&self, user_id: Uuid) -> Box<dyn ChangeSubscription> {
        let mut channels = self.channels.lock().unwrap_or_else(PoisonError::into_inner);
        channels.retain(|_, sender| sender.receiver_count() > 0);
        let receiver = channels
            .entry(user_id)
            .or_insert_with(|| broadcast::channel(CHANNEL_CAPACITY).0)
            .subscribe();
        Box::new(BroadcastSubscription { receiver })
    }
}

struct BroadcastSubscription {
    receiver: broadcast::Receiver<UserEvent>,
}

#[async_trait]
impl ChangeSubscription for BroadcastSubscription {
    async fn next(&mut self) -> Option<UserEvent> {
        match self.receiver.recv().await {
            Ok(event) => Some(event),
            Err(RecvError::Lagged(_)) => Some(UserEvent::Missed),
            Err(RecvError::Closed) => None,
        }
    }
}

#[cfg(test)]
mod tests {
    use std::time::Duration;

    use super::*;

    async fn received(subscription: &mut Box<dyn ChangeSubscription>) -> Option<UserEvent> {
        tokio::time::timeout(Duration::from_millis(50), subscription.next())
            .await
            .ok()
            .flatten()
    }

    #[tokio::test]
    async fn delivers_only_to_the_same_user() {
        let notifier = InProcessChangeNotifier::new();
        let (alice, bob) = (Uuid::new_v4(), Uuid::new_v4());
        let mut alice_device_1 = notifier.subscribe(alice);
        let mut alice_device_2 = notifier.subscribe(alice);
        let mut bob_device = notifier.subscribe(bob);

        notifier.publish(alice, UserEvent::ProfileChanged);

        assert_eq!(
            received(&mut alice_device_1).await,
            Some(UserEvent::ProfileChanged)
        );
        assert_eq!(
            received(&mut alice_device_2).await,
            Some(UserEvent::ProfileChanged)
        );
        assert_eq!(received(&mut bob_device).await, None);
    }

    #[tokio::test]
    async fn lagged_subscriber_learns_it_missed_events() {
        let notifier = InProcessChangeNotifier::new();
        let user = Uuid::new_v4();
        let mut subscription = notifier.subscribe(user);

        for _ in 0..CHANNEL_CAPACITY * 2 {
            notifier.publish(user, UserEvent::DataChanged);
        }

        assert_eq!(received(&mut subscription).await, Some(UserEvent::Missed));
    }

    #[tokio::test]
    async fn publishing_without_subscribers_drops_the_channel() {
        let notifier = InProcessChangeNotifier::new();
        let user = Uuid::new_v4();
        drop(notifier.subscribe(user));

        notifier.publish(user, UserEvent::DataChanged);

        assert!(notifier.channels.lock().unwrap().is_empty());
    }
}
