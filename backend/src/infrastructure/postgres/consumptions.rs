use sqlx::PgExecutor;
use uuid::Uuid;

use crate::{domain::error::StorageError, entities::ordering::ShopConsumption};

#[tracing::instrument(skip_all, name = "db.consumptions.shop_consumptions")]

pub(crate) async fn shop_consumptions(
    executor: impl PgExecutor<'_>,
    shop_id: Uuid,
    limit: i64,
) -> Result<Vec<ShopConsumption>, StorageError> {
    // `sequence`, not `consumed_at`: timestamps can tie.
    let rows: Vec<(Uuid, Uuid, Uuid, i64)> = sqlx::query_as(
        "SELECT user_id, basket_id, item_id, consumed_at_ms FROM ( \
             SELECT ch.user_id, ch.basket_id, bi.item_id, ch.sequence, \
             (EXTRACT(EPOCH FROM ch.consumed_at) * 1000)::BIGINT AS consumed_at_ms \
             FROM consumption_history ch \
             JOIN basket_items bi ON bi.id = ch.basket_item_id \
             WHERE ch.shop_id = $1 \
             ORDER BY ch.sequence DESC \
             LIMIT $2 \
         ) recent \
         ORDER BY user_id, basket_id, sequence",
    )
    .bind(shop_id)
    .bind(limit)
    .fetch_all(executor)
    .await?;
    Ok(rows
        .into_iter()
        .map(
            |(user_id, basket_id, item_id, consumed_at_ms)| ShopConsumption {
                user_id,
                basket_id,
                item_id,
                consumed_at_ms,
            },
        )
        .collect())
}
