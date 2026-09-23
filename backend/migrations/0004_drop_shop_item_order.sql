-- A shop's learned order now lives only in its snapshots in sync_changes
-- (which is what clients receive anyway); a separate copy is redundant.
DROP TABLE shop_item_order;
