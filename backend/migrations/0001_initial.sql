CREATE TABLE users (
    id UUID PRIMARY KEY,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE sessions (
    id TEXT PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    expires_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX sessions_expires_at_idx ON sessions (expires_at);

CREATE TABLE items (
    id UUID PRIMARY KEY,
    canonical_name TEXT NOT NULL UNIQUE,
    display_name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- The UNIQUE constraint above only serves exact-match lookups/upserts. A
-- plain btree index can't serve `LIKE 'prefix%'` under a non-C locale (this
-- database is en_US.utf8), which is what /items/search does on every
-- keystroke — without this, that query is a full table scan.
CREATE INDEX items_canonical_name_pattern_idx ON items (canonical_name text_pattern_ops);

CREATE TABLE baskets (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    version BIGINT NOT NULL DEFAULT 1 CHECK (version > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE TABLE basket_items (
    id UUID PRIMARY KEY,
    basket_id UUID NOT NULL REFERENCES baskets(id) ON DELETE CASCADE,
    item_id UUID NOT NULL REFERENCES items(id),
    display_name TEXT NOT NULL,
    added_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    removed_at TIMESTAMPTZ
);

CREATE INDEX basket_items_active_idx ON basket_items (basket_id, added_at)
    WHERE removed_at IS NULL;

-- Only one *active* row per (basket_id, item_id): re-adding an item after
-- it was removed/consumed reactivates the existing (now-inactive) row
-- instead of being blocked by a plain UNIQUE constraint, which would
-- otherwise permanently occupy the slot.
CREATE UNIQUE INDEX basket_items_basket_item_active_uidx
    ON basket_items (basket_id, item_id)
    WHERE removed_at IS NULL;

-- Backs every /items/search and DELETE /items/{id} query, all of which
-- filter basket_items by item_id.
CREATE INDEX basket_items_item_id_idx ON basket_items (item_id);

CREATE TABLE shops (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    version BIGINT NOT NULL DEFAULT 1 CHECK (version > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE TABLE shop_item_order (
    shop_id UUID NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
    item_id UUID NOT NULL REFERENCES items(id),
    position INTEGER NOT NULL CHECK (position >= 0),
    PRIMARY KEY (shop_id, item_id),
    UNIQUE (shop_id, position)
);

-- Learned transition weights between items at a shop, built up from
-- consumption_history: incremented every time `to_item` is consumed right
-- after `from_item` in the same basket at this shop.
CREATE TABLE shop_item_transitions (
    shop_id UUID NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
    from_item_id UUID NOT NULL REFERENCES items(id),
    to_item_id UUID NOT NULL REFERENCES items(id),
    weight INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (shop_id, from_item_id, to_item_id)
);

CREATE TABLE consumption_history (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    basket_id UUID NOT NULL REFERENCES baskets(id) ON DELETE CASCADE,
    basket_item_id UUID NOT NULL REFERENCES basket_items(id) ON DELETE CASCADE,
    shop_id UUID NOT NULL REFERENCES shops(id),
    consumed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    -- Unambiguous ordering for "what was consumed right before this" within
    -- a basket: consumed_at alone can tie.
    sequence BIGSERIAL
);

-- Backs "find the previous item consumed in this basket", run on every
-- ConsumeBasketItem.
CREATE INDEX consumption_history_basket_sequence_idx
    ON consumption_history (basket_id, sequence DESC);

-- Backs the ON DELETE CASCADE from basket_items: without this, deleting a
-- basket_items row (see DELETE /items/{id}) has to scan the whole,
-- ever-growing history table to find rows to cascade.
CREATE INDEX consumption_history_basket_item_id_idx
    ON consumption_history (basket_item_id);

CREATE TABLE processed_commands (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    command_id UUID NOT NULL,
    outcome JSONB NOT NULL,
    processed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, command_id)
);

CREATE TABLE sync_changes (
    cursor BIGSERIAL PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    command_id UUID NOT NULL,
    entity_type TEXT NOT NULL,
    entity_id UUID NOT NULL,
    operation TEXT NOT NULL CHECK (operation IN ('upsert', 'delete')),
    version BIGINT NOT NULL,
    snapshot JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX sync_changes_user_cursor_idx ON sync_changes (user_id, cursor);
