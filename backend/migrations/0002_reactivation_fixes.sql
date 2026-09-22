-- Reactivating a basket_items row now adopts the client's freshly-generated
-- id (see AddBasketItem in domain/command.rs) instead of keeping the old
-- row's id, so the client and server always agree on the id of an item the
-- client just optimistically added. consumption_history must follow that id
-- change rather than blocking it.
ALTER TABLE consumption_history
    DROP CONSTRAINT consumption_history_basket_item_id_fkey,
    ADD CONSTRAINT consumption_history_basket_item_id_fkey
        FOREIGN KEY (basket_item_id) REFERENCES basket_items(id)
        ON DELETE CASCADE ON UPDATE CASCADE;

-- AddBasketItem's reactivation path looks up a soft-deleted row via
-- `WHERE basket_id = $1 AND item_id = $2 AND removed_at IS NOT NULL`, the
-- opposite predicate of the two existing (basket_id, item_id)-shaped
-- indexes, which are both scoped to `WHERE removed_at IS NULL`. Without
-- this, re-adding a previously removed item scans by item_id alone across
-- every user's basket_items for that (globally shared) item.
CREATE INDEX basket_items_basket_item_inactive_idx
    ON basket_items (basket_id, item_id)
    WHERE removed_at IS NOT NULL;
