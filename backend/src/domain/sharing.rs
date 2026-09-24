//! Sharing baskets and shops. There are no roles: every member has full
//! rights, including adding and removing any member (removing yourself is
//! leaving) and deleting the entity for everyone.

use std::{collections::HashSet, sync::Arc};

use uuid::Uuid;

use crate::{
    domain::{
        auth::normalize_email,
        command::{
            CommandRepository, CommandUnitOfWork, append_for_members, basket_upsert, shop_upsert,
        },
        error::StorageError,
        notification::ChangeNotifier,
    },
    entities::{
        membership::{Member, SharedEntity},
        sync::ChangedEntity,
    },
};

#[derive(Debug)]
pub enum SharingError {
    /// The entity doesn't exist, is deleted, or the requester isn't a member
    /// (indistinguishable on purpose), or the member to remove isn't one.
    NotFound,
    /// No account with that email.
    UserNotFound,
    Storage(StorageError),
}

impl From<StorageError> for SharingError {
    fn from(error: StorageError) -> Self {
        Self::Storage(error)
    }
}

/// Membership changes run as a unit of work like commands, under the same
/// lock and through the same change logs, but aren't client commands: they're
/// online-only and not deduplicated by command id.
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

    pub async fn list(
        &self,
        user_id: Uuid,
        entity: SharedEntity,
    ) -> Result<Vec<Member>, SharingError> {
        let mut unit = self.repository.begin().await?;
        version_as_member(unit.as_mut(), entity, user_id).await?;
        let members = unit.members().list(entity).await?;
        unit.commit().await?;
        Ok(members)
    }

    /// Adds the account with `email`; a no-op if it already is a member. All
    /// members, including the new one, receive the current state (with the
    /// new member count) through their change logs. Sharing a basket doesn't
    /// share any shop, or vice versa.
    pub async fn add(
        &self,
        user_id: Uuid,
        entity: SharedEntity,
        email: &str,
    ) -> Result<(), SharingError> {
        let mut unit = self.repository.begin().await?;
        version_as_member(unit.as_mut(), entity, user_id).await?;
        let new_member = unit
            .members()
            .find_user_by_email(&normalize_email(email))
            .await?
            .ok_or(SharingError::UserNotFound)?;

        if !unit.members().add(entity, new_member).await? {
            unit.commit().await?;
            return Ok(());
        }
        let mut recipients = HashSet::new();
        append_current_state(unit.as_mut(), entity, &mut recipients).await?;
        unit.commit().await?;

        for recipient in recipients {
            self.notifier.publish(recipient);
        }
        Ok(())
    }

    /// Removes `member_id` (possibly the requester: leaving). They receive a
    /// delete through their change log, so the entity disappears from their
    /// devices; the remaining members receive the current state with the new
    /// member count. When the last member leaves, the entity is deleted.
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
        // The requester is a member, so the only one left can only be
        // themselves leaving. Delete while still a member, since deleting
        // requires membership.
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

        for recipient in recipients {
            self.notifier.publish(recipient);
        }
        Ok(())
    }
}

/// Sends the entity's current state to all its current members. The version
/// isn't bumped: only the member count changed, which no command depends on.
async fn append_current_state(
    unit: &mut dyn CommandUnitOfWork,
    entity: SharedEntity,
    recipients: &mut HashSet<Uuid>,
) -> Result<(), StorageError> {
    let current = match entity {
        SharedEntity::Basket(id) => basket_upsert(unit.baskets().snapshot(id).await?),
        SharedEntity::Shop(id) => shop_upsert(unit.shops().snapshot(id).await?),
    };
    append_for_members(unit, Uuid::new_v4(), &current, recipients).await
}

/// The entity's current version if it exists, isn't deleted, and `user_id`
/// is a member; `NotFound` otherwise.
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
