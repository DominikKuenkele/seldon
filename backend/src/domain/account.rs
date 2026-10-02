use std::{collections::HashSet, sync::Arc};

use uuid::Uuid;

use crate::domain::{
    command::CommandRepository,
    error::StorageError,
    notification::{ChangeNotifier, publish_to},
    sharing::{self, SharingError, append_current_state},
};
use crate::entities::notification::UserEvent;

pub struct Handler {
    repository: Arc<dyn CommandRepository>,
    sharing: Arc<sharing::Handler>,
    notifier: Arc<dyn ChangeNotifier>,
}

impl Handler {
    pub fn new(
        repository: Arc<dyn CommandRepository>,
        sharing: Arc<sharing::Handler>,
        notifier: Arc<dyn ChangeNotifier>,
    ) -> Self {
        Self {
            repository,
            sharing,
            notifier,
        }
    }

    #[tracing::instrument(
        skip_all,
        fields(%guest_id, user_id = %into, notified_users = tracing::field::Empty, notified_devices = tracing::field::Empty)
    )]
    pub async fn merge_guest(&self, guest_id: Uuid, into: Uuid) -> Result<(), StorageError> {
        let mut unit = self.repository.begin().await?;
        if !unit.accounts().is_guest(guest_id).await? {
            return unit.commit().await;
        }
        let mut recipients = HashSet::from([into]);
        for entity in unit.accounts().memberships(guest_id).await? {
            unit.members().remove(entity, guest_id).await?;
            unit.members().add(entity, into).await?;
            append_current_state(unit.as_mut(), entity, &mut recipients).await?;
        }
        unit.accounts().transfer_history(guest_id, into).await?;
        unit.accounts().delete_user(guest_id).await?;
        unit.commit().await?;

        publish_to(self.notifier.as_ref(), recipients, UserEvent::DataChanged);
        Ok(())
    }

    #[tracing::instrument(skip_all, fields(%user_id))]
    pub async fn delete_user(&self, user_id: Uuid) -> Result<(), StorageError> {
        let entities = {
            let mut unit = self.repository.begin().await?;
            let entities = unit.accounts().memberships(user_id).await?;
            unit.commit().await?;
            entities
        };
        for entity in entities {
            match self.sharing.remove(user_id, entity, user_id).await {
                Ok(()) | Err(SharingError::NotFound) => {}
                Err(SharingError::Storage(error)) => return Err(error),
                Err(other) => unreachable!("leaving never fails with {other:?}"),
            }
        }
        let mut unit = self.repository.begin().await?;
        unit.accounts().delete_user(user_id).await?;
        unit.commit().await
    }
}
