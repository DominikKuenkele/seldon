CREATE TABLE users (
    id UUID PRIMARY KEY,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    is_debug BOOLEAN NOT NULL DEFAULT FALSE,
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

-- A plain btree index can't serve LIKE 'prefix%' (item search) under a non-C locale.
CREATE INDEX items_canonical_name_pattern_idx ON items (canonical_name text_pattern_ops);

CREATE TABLE baskets (
    id UUID PRIMARY KEY,
    name TEXT NOT NULL,
    version BIGINT NOT NULL DEFAULT 1 CHECK (version > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE TABLE basket_members (
    basket_id UUID NOT NULL REFERENCES baskets(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    added_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (basket_id, user_id)
);

CREATE INDEX basket_members_user_id_idx ON basket_members (user_id);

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

-- One active row per item; re-adding reactivates the inactive row instead.
CREATE UNIQUE INDEX basket_items_basket_item_active_uidx
    ON basket_items (basket_id, item_id)
    WHERE removed_at IS NULL;

-- Backs the reactivation lookup, the opposite predicate of the index above.
CREATE INDEX basket_items_basket_item_inactive_idx
    ON basket_items (basket_id, item_id)
    WHERE removed_at IS NOT NULL;

CREATE INDEX basket_items_item_id_idx ON basket_items (item_id);

CREATE TABLE shops (
    id UUID PRIMARY KEY,
    name TEXT NOT NULL,
    version BIGINT NOT NULL DEFAULT 1 CHECK (version > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE TABLE shop_members (
    shop_id UUID NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    added_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (shop_id, user_id)
);

CREATE INDEX shop_members_user_id_idx ON shop_members (user_id);

-- The solved order has no table: it lives only in the shops' snapshots.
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
    -- Reactivation adopts the client's new basket_items id.
    basket_item_id UUID NOT NULL REFERENCES basket_items(id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    shop_id UUID NOT NULL REFERENCES shops(id),
    -- By the shopper's device clock.
    consumed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    -- consumed_at alone can tie.
    sequence BIGSERIAL
);

CREATE INDEX consumption_history_chain_idx
    ON consumption_history (basket_id, shop_id, user_id, sequence DESC);

-- Backs the ON DELETE CASCADE from basket_items.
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

-- Finds a shop's latest snapshot, where its order lives.
CREATE INDEX sync_changes_entity_cursor_idx ON sync_changes (entity_id, cursor DESC);
