CREATE TABLE users (
    id UUID PRIMARY KEY,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    -- Allowed to see ordering internals (transition graph, consumption
    -- sequence) via /debug/*. Granted by hand in SQL; there is no admin UI.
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

-- The UNIQUE constraint above only serves exact-match lookups/upserts. A
-- plain btree index can't serve `LIKE 'prefix%'` under a non-C locale (this
-- database is en_US.utf8), which is what /items/search does on every
-- keystroke — without this, that query is a full table scan.
CREATE INDEX items_canonical_name_pattern_idx ON items (canonical_name text_pattern_ops);

-- Baskets and shops have no owner: each has a set of members (below) with
-- equal, full rights (edit, share, remove members, delete for everyone).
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

-- Only one *active* row per (basket_id, item_id): re-adding an item after
-- it was removed/consumed reactivates the existing (now-inactive) row
-- instead of being blocked by a plain UNIQUE constraint, which would
-- otherwise permanently occupy the slot.
CREATE UNIQUE INDEX basket_items_basket_item_active_uidx
    ON basket_items (basket_id, item_id)
    WHERE removed_at IS NULL;

-- AddBasketItem's reactivation path looks up a soft-deleted row via
-- `WHERE basket_id = $1 AND item_id = $2 AND removed_at IS NOT NULL`, the
-- opposite predicate of the two indexes above. Without this, re-adding a
-- previously removed item scans by item_id alone across every basket's rows
-- for that (globally shared) item.
CREATE INDEX basket_items_basket_item_inactive_idx
    ON basket_items (basket_id, item_id)
    WHERE removed_at IS NOT NULL;

-- Backs every /items/search and DELETE /items/{id} query, all of which
-- filter basket_items by item_id.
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

-- One learned graph per shop, shared by all its members: incremented every
-- time `to_item` is consumed right after `from_item` by the same shopper in
-- the same basket at this shop (see "Ordering feature" in backend/CLAUDE.md).
-- The solved order itself has no table: it lives only in the shop's
-- snapshots in sync_changes, which is what clients receive.
CREATE TABLE shop_item_transitions (
    shop_id UUID NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
    from_item_id UUID NOT NULL REFERENCES items(id),
    to_item_id UUID NOT NULL REFERENCES items(id),
    weight INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (shop_id, from_item_id, to_item_id)
);

CREATE TABLE consumption_history (
    id UUID PRIMARY KEY,
    -- Who consumed it.
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    basket_id UUID NOT NULL REFERENCES baskets(id) ON DELETE CASCADE,
    -- ON UPDATE CASCADE: reactivating a basket_items row adopts the client's
    -- freshly-generated id, so the client and server always agree on the id
    -- of an item the client just optimistically added.
    basket_item_id UUID NOT NULL REFERENCES basket_items(id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    shop_id UUID NOT NULL REFERENCES shops(id),
    -- When the shopper ticked it off, by their device's clock.
    consumed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    -- Unambiguous ordering for "what was consumed right before this":
    -- consumed_at alone can tie.
    sequence BIGSERIAL
);

-- Backs "find this shopper's previous consumption in this basket at this
-- shop", run on every ConsumeBasketItem.
CREATE INDEX consumption_history_chain_idx
    ON consumption_history (basket_id, shop_id, user_id, sequence DESC);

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

-- Per-user change logs: every change to a basket or shop gets one row per
-- member, each with its recipient's own cursor.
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

-- A shop's current order lives only in its latest snapshot; sharing a shop
-- finds that snapshot by entity, not by recipient.
CREATE INDEX sync_changes_entity_cursor_idx ON sync_changes (entity_id, cursor DESC);
