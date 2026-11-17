use std::{collections::HashSet, sync::Arc};

use uuid::Uuid;

use crate::{
    domain::{
        command::{CommandRepository, CommandUnitOfWork, append_for_members},
        error::StorageError,
        notification::{ChangeNotifier, publish_to},
    },
    entities::notification::UserEvent,
    entities::{
        membership::{Member, SharedEntity},
        sync::ChangedEntity,
    },
    libs::text::normalize_email,
};

#[derive(Debug)]
pub enum SharingError {
    /// Also when the requester isn't a member: indistinguishable on purpose.
    NotFound,
    UserNotFound,
    LoginRequired,
    OwnEmail,
    Storage(StorageError),
}

impl From<StorageError> for SharingError {
    fn from(error: StorageError) -> Self {
        Self::Storage(error)
    }
}

/// Not client commands: online-only, so not deduplicated by command id.
pub struct Handler {
    repository: Arc<dyn CommandRepository>,
    notifier: Arc<dyn ChangeNotifier>,
}

impl Handler {
    pub fn new(repository: Arc<dyn CommandRepository>, notifier: Arc<dyn ChangeNotifier>) -> Self {
        Self {
            repository,
            notifier,
        }
    }

    #[tracing::instrument(skip_all, fields(%user_id))]
    pub async fn contacts(&self, user_id: Uuid) -> Result<Vec<Member>, SharingError> {
        let mut unit = self.repository.begin_read_only().await?;
        let contacts = unit.members().contacts(user_id).await?;
        unit.commit().await?;
        Ok(contacts)
    }

    #[tracing::instrument(skip_all, fields(%user_id, entity = entity.kind()))]
    pub async fn list(
        &self,
        user_id: Uuid,
        entity: SharedEntity,
    ) -> Result<Vec<Member>, SharingError> {
        let mut unit = self.repository.begin_read_only().await?;
        version_as_member(unit.as_mut(), entity, user_id).await?;
        let members = unit.members().list(entity).await?;
        unit.commit().await?;
        Ok(members)
    }

    #[tracing::instrument(
        skip_all,
        fields(%user_id, entity = entity.kind(), notified_users = tracing::field::Empty, notified_devices = tracing::field::Empty)
    )]
    pub async fn add(
        &self,
        user_id: Uuid,
        entity: SharedEntity,
        email: &str,
    ) -> Result<(), SharingError> {
        let mut unit = self.repository.begin().await?;
        version_as_member(unit.as_mut(), entity, user_id).await?;
        if unit.accounts().is_guest(user_id).await? {
            return Err(SharingError::LoginRequired);
        }
        let email = normalize_email(email);
        let own_email = unit.accounts().verified_email(user_id).await?;
        if own_email.is_some_and(|own| normalize_email(&own) == email) {
            return Err(SharingError::OwnEmail);
        }
        let new_members = unit.members().find_users_by_verified_email(&email).await?;
        if new_members.is_empty() {
            return Err(SharingError::UserNotFound);
        }

        let mut added_any = false;
        for new_member in new_members {
            added_any |= unit.members().add(entity, new_member).await?;
        }
        let mut recipients = HashSet::new();
        if added_any {
            append_current_state(unit.as_mut(), entity, &mut recipients).await?;
        }
        unit.commit().await?;

        publish_to(self.notifier.as_ref(), recipients, UserEvent::DataChanged);
        Ok(())
    }

    #[tracing::instrument(
        skip_all,
        fields(%user_id, entity = entity.kind(), notified_users = tracing::field::Empty, notified_devices = tracing::field::Empty)
    )]
    pub async fn remove(
        &self,
        user_id: Uuid,
        entity: SharedEntity,
        member_id: Uuid,
    ) -> Result<(), SharingError> {
        let mut unit = self.repository.begin().await?;
        let mut version = version_as_member(unit.as_mut(), entity, user_id).await?;

        let members = unit.members().ids(entity).await?;
        if !members.contains(&member_id) {
            return Err(SharingError::NotFound);
        }
        // The last member can only be the requester leaving. Delete while still a
        // member, since deleting requires membership.
        if members.len() == 1 {
            version = match entity {
                SharedEntity::Basket(id) => unit.baskets().soft_delete(id, user_id).await?,
                SharedEntity::Shop(id) => unit.shops().soft_delete(id, user_id).await?,
            };
        }
        unit.members().remove(entity, member_id).await?;

        let mut recipients = HashSet::from([member_id]);
        if members.len() > 1 {
            append_current_state(unit.as_mut(), entity, &mut recipients).await?;
        }

        let removed = match entity {
            SharedEntity::Basket(id) => ChangedEntity::Basket {
                id,
                version,
                snapshot: None,
                moved_out: Vec::new(),
            },
            SharedEntity::Shop(id) => ChangedEntity::Shop {
                id,
                version,
                snapshot: None,
            },
        };
        unit.change_log()
            .append(&[member_id], Uuid::new_v4(), &removed)
            .await?;
        unit.commit().await?;

        publish_to(self.notifier.as_ref(), recipients, UserEvent::DataChanged);
        Ok(())
    }
}

/// No version bump: only the member count changed, which no command depends on.
pub(crate) async fn append_current_state(
    unit: &mut dyn CommandUnitOfWork,
    entity: SharedEntity,
    recipients: &mut HashSet<Uuid>,
) -> Result<(), StorageError> {
    let current = match entity {
        SharedEntity::Basket(id) => unit.baskets().current_state(id).await?,
        SharedEntity::Shop(id) => unit.shops().current_state(id).await?,
    };
    append_for_members(unit, Uuid::new_v4(), &current, recipients).await
}

async fn version_as_member(
    unit: &mut dyn CommandUnitOfWork,
    entity: SharedEntity,
    user_id: Uuid,
) -> Result<i64, SharingError> {
    let version = match entity {
        SharedEntity::Basket(id) => unit.baskets().version(id, user_id).await?,
        SharedEntity::Shop(id) => unit.shops().version(id, user_id).await?,
    };
    version.ok_or(SharingError::NotFound)
}
