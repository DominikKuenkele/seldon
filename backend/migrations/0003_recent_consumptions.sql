-- Backs reading only a shop's most recent purchases for a solve.
CREATE INDEX consumption_history_shop_recent_idx
    ON consumption_history (shop_id, sequence DESC);
