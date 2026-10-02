use sqlx::PgExecutor;
use uuid::Uuid;

use crate::{domain::error::StorageError, entities::ordering::ShopConsumption};

#[tracing::instrument(skip_all, name = "db.consumptions.shop_consumptions")]

pub(crate) async fn shop_consumptions(
    executor: impl PgExecutor<'_>,
    shop_id: Uuid,
) -> Result<Vec<ShopConsumption>, StorageError> {
    // `sequence`, not `consumed_at`: timestamps can tie.
    let rows: Vec<(Uuid, Uuid, Uuid, i64)> = sqlx::query_as(
        "SELECT ch.user_id, ch.basket_id, bi.item_id, \
         (EXTRACT(EPOCH FROM ch.consumed_at) * 1000)::BIGINT \
         FROM consumption_history ch \
         JOIN basket_items bi ON bi.id = ch.basket_item_id \
         WHERE ch.shop_id = $1 \
         ORDER BY ch.user_id, ch.basket_id, ch.sequence",
    )
    .bind(shop_id)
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
