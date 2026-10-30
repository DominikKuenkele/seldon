use async_trait::async_trait;
use sqlx::AssertSqlSafe;
use uuid::Uuid;

use super::PgCommandUnitOfWork;
use crate::{
    domain::{command::MemberRepository, error::StorageError},
    entities::{
        membership::{Member, SharedEntity},
        sync::LiveEntity,
    },
    infrastructure::postgres::enums::EntityType,
};

fn membership(entity: SharedEntity) -> (&'static str, &'static str, Uuid) {
    match entity {
        SharedEntity::Basket(id) => ("basket_members", "basket_id", id),
        SharedEntity::Shop(id) => ("shop_members", "shop_id", id),
    }
}

#[async_trait]
impl MemberRepository for PgCommandUnitOfWork {
    #[tracing::instrument(skip_all, name = "db.members.live_entities")]
    async fn live_entities(&mut self, user_id: Uuid) -> Result<Vec<LiveEntity>, StorageError> {
        let rows: Vec<(EntityType, Uuid, i64, i32)> = sqlx::query_as(
            "SELECT 'basket'::entity_type, b.id, b.version, \
             (SELECT COUNT(*)::INT FROM basket_members x WHERE x.basket_id = b.id) \
             FROM basket_members m JOIN baskets b ON b.id = m.basket_id AND b.deleted_at IS NULL \
             WHERE m.user_id = $1 \
             UNION ALL \
             SELECT 'shop'::entity_type, s.id, s.version, \
             (SELECT COUNT(*)::INT FROM shop_members x WHERE x.shop_id = s.id) \
             FROM shop_members m JOIN shops s ON s.id = m.shop_id AND s.deleted_at IS NULL \
             WHERE m.user_id = $1",
        )
        .bind(user_id)
        .fetch_all(&mut *self.transaction)
        .await?;
        Ok(rows
            .into_iter()
            .map(|(entity_type, id, version, member_count)| LiveEntity {
                entity: match entity_type {
                    EntityType::Basket => SharedEntity::Basket(id),
                    EntityType::Shop => SharedEntity::Shop(id),
                },
                version,
                member_count,
            })
            .collect())
    }

    #[tracing::instrument(skip_all, name = "db.members.ids")]
    async fn ids(&mut self, entity: SharedEntity) -> Result<Vec<Uuid>, StorageError> {
        let (table, column, id) = membership(entity);
        Ok(sqlx::query_scalar(AssertSqlSafe(format!(
            "SELECT user_id FROM {table} WHERE {column} = $1 ORDER BY user_id"
        )))
        .bind(id)
        .fetch_all(&mut *self.transaction)
        .await?)
    }

    #[tracing::instrument(skip_all, name = "db.members.list")]
    async fn list(&mut self, entity: SharedEntity) -> Result<Vec<Member>, StorageError> {
        let (table, column, id) = membership(entity);
        let rows: Vec<(Uuid, Option<String>)> = sqlx::query_as(AssertSqlSafe(format!(
            "SELECT u.id, u.email FROM {table} m JOIN users u ON u.id = m.user_id \
             WHERE m.{column} = $1 ORDER BY m.added_at, u.id"
        )))
        .bind(id)
        .fetch_all(&mut *self.transaction)
        .await?;
        Ok(rows
            .into_iter()
            .map(|(user_id, email)| Member { user_id, email })
            .collect())
    }

    #[tracing::instrument(skip_all, name = "db.members.contacts")]
    async fn contacts(&mut self, user_id: Uuid) -> Result<Vec<Member>, StorageError> {
        let rows: Vec<(Uuid, Option<String>)> = sqlx::query_as(
            "SELECT u.id, u.email FROM users u WHERE u.id IN ( \
                 SELECT other.user_id FROM basket_members mine \
                 JOIN baskets b ON b.id = mine.basket_id AND b.deleted_at IS NULL \
                 JOIN basket_members other ON other.basket_id = mine.basket_id \
                 WHERE mine.user_id = $1 \
                 UNION \
                 SELECT other.user_id FROM shop_members mine \
                 JOIN shops s ON s.id = mine.shop_id AND s.deleted_at IS NULL \
                 JOIN shop_members other ON other.shop_id = mine.shop_id \
                 WHERE mine.user_id = $1 \
             ) AND u.id <> $1 AND u.email IS NOT NULL AND u.email_verified \
             AND lower(u.email) IS DISTINCT FROM \
                 (SELECT lower(email) FROM users WHERE id = $1 AND email_verified) \
             ORDER BY u.email",
        )
        .bind(user_id)
        .fetch_all(&mut *self.transaction)
        .await?;
        Ok(rows
            .into_iter()
            .map(|(user_id, email)| Member { user_id, email })
            .collect())
    }

    #[tracing::instrument(skip_all, name = "db.members.add")]
    async fn add(&mut self, entity: SharedEntity, user_id: Uuid) -> Result<bool, StorageError> {
        let (table, column, id) = membership(entity);
        let inserted = sqlx::query(AssertSqlSafe(format!(
            "INSERT INTO {table} ({column}, user_id) VALUES ($1, $2) ON CONFLICT DO NOTHING"
        )))
        .bind(id)
        .bind(user_id)
        .execute(&mut *self.transaction)
        .await?;
        Ok(inserted.rows_affected() == 1)
    }

    #[tracing::instrument(skip_all, name = "db.members.remove")]
    async fn remove(&mut self, entity: SharedEntity, user_id: Uuid) -> Result<bool, StorageError> {
        let (table, column, id) = membership(entity);
        let deleted = sqlx::query(AssertSqlSafe(format!(
            "DELETE FROM {table} WHERE {column} = $1 AND user_id = $2"
        )))
        .bind(id)
        .bind(user_id)
        .execute(&mut *self.transaction)
        .await?;
        Ok(deleted.rows_affected() == 1)
    }

    #[tracing::instrument(skip_all, name = "db.members.find_users_by_verified_email")]
    async fn find_users_by_verified_email(
        &mut self,
        email: &str,
    ) -> Result<Vec<Uuid>, StorageError> {
        Ok(sqlx::query_scalar(
            "SELECT id FROM users WHERE lower(email) = lower($1) AND email_verified",
        )
        .bind(email)
        .fetch_all(&mut *self.transaction)
        .await?)
    }
}
