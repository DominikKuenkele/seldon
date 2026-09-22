-- A plain UNIQUE(basket_id, item_id) blocks re-adding an item after it was
-- removed/consumed, since the old (removed) row still occupies the slot.
-- Only one *active* row per (basket_id, item_id) should be enforced.
ALTER TABLE basket_items DROP CONSTRAINT basket_items_basket_id_item_id_key;

CREATE UNIQUE INDEX basket_items_basket_item_active_uidx
    ON basket_items (basket_id, item_id)
    WHERE removed_at IS NULL;
