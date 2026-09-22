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

CREATE TABLE baskets (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    version BIGINT NOT NULL DEFAULT 1 CHECK (version > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX baskets_owner_active_idx ON baskets (owner_id, updated_at DESC)
    WHERE deleted_at IS NULL;

CREATE TABLE basket_items (
    id UUID PRIMARY KEY,
    basket_id UUID NOT NULL REFERENCES baskets(id) ON DELETE CASCADE,
    item_id UUID NOT NULL REFERENCES items(id),
    display_name TEXT NOT NULL,
    added_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    removed_at TIMESTAMPTZ,
    UNIQUE (basket_id, item_id)
);

CREATE INDEX basket_items_active_idx ON basket_items (basket_id, added_at)
    WHERE removed_at IS NULL;

CREATE TABLE shops (
    id UUID PRIMARY KEY,
    owner_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    version BIGINT NOT NULL DEFAULT 1 CHECK (version > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);

CREATE INDEX shops_owner_active_idx ON shops (owner_id, updated_at DESC)
    WHERE deleted_at IS NULL;

CREATE TABLE shop_item_order (
    shop_id UUID NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
    item_id UUID NOT NULL REFERENCES items(id),
    position INTEGER NOT NULL CHECK (position >= 0),
    PRIMARY KEY (shop_id, item_id),
    UNIQUE (shop_id, position)
);

CREATE TABLE consumption_history (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    basket_id UUID NOT NULL REFERENCES baskets(id) ON DELETE CASCADE,
    basket_item_id UUID NOT NULL REFERENCES basket_items(id) ON DELETE CASCADE,
    shop_id UUID NOT NULL REFERENCES shops(id),
    consumed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX consumption_history_lookup_idx
    ON consumption_history (user_id, basket_id, consumed_at DESC);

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