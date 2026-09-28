CREATE TYPE user_kind AS ENUM ('anonymous', 'direct', 'oidc');
CREATE TYPE entity_type AS ENUM ('basket', 'shop');
CREATE TYPE change_operation AS ENUM ('upsert', 'delete');

CREATE TABLE users (
    id UUID PRIMARY KEY,
    kind user_kind NOT NULL,
    email TEXT,
    email_verified BOOLEAN NOT NULL DEFAULT FALSE,
    is_debug BOOLEAN NOT NULL DEFAULT FALSE,
    -- NULL: follow the device's language.
    language TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- OIDC users may share an address with a direct user; they are separate people to us.
CREATE UNIQUE INDEX users_direct_email_uidx ON users (email) WHERE kind = 'direct';

CREATE INDEX users_verified_email_idx ON users (email) WHERE email_verified;

CREATE TABLE password_credentials (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    password_hash TEXT NOT NULL
);

CREATE TABLE totp_credentials (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    -- NULL while a first authenticator is only pending.
    secret BYTEA,
    -- A replacement authenticator only takes over once a code from it was confirmed.
    pending_secret BYTEA,
    -- A code is valid for a whole time step; remembering the step blocks replays.
    last_used_step BIGINT
);

CREATE TABLE recovery_codes (
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    code_hash TEXT NOT NULL,
    PRIMARY KEY (user_id, code_hash)
);

CREATE TABLE oidc_identities (
    issuer TEXT NOT NULL,
    subject TEXT NOT NULL,
    user_id UUID NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    refresh_token BYTEA,
    checked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (issuer, subject)
);

CREATE TABLE sessions (
    id UUID PRIMARY KEY,
    token_hash BYTEA NOT NULL UNIQUE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_used_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX sessions_user_id_idx ON sessions (user_id);
CREATE INDEX sessions_last_used_at_idx ON sessions (last_used_at);

CREATE TABLE login_challenges (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    guest_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
    device_name TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    expires_at TIMESTAMPTZ NOT NULL
);

-- Accounts only exist once email and authenticator are confirmed, so an abandoned
-- sign-up never blocks an address. A taken address gets a row too, whose code is
-- never sent, so the answers can't tell the two apart.
CREATE TABLE pending_registrations (
    id UUID PRIMARY KEY,
    -- Chosen up front: a passkey created during sign-up is bound to it.
    user_id UUID NOT NULL,
    email TEXT NOT NULL,
    email_code_hash TEXT NOT NULL,
    email_confirmed BOOLEAN NOT NULL DEFAULT FALSE,
    password_hash TEXT,
    totp_secret BYTEA,
    guest_user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    device_name TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    expires_at TIMESTAMPTZ NOT NULL
);

-- `user_id` is NULL for an unknown address, so both answer alike.
CREATE TABLE password_resets (
    id UUID PRIMARY KEY,
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    email_code_hash TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    expires_at TIMESTAMPTZ NOT NULL
);

CREATE TABLE passkeys (
    id UUID PRIMARY KEY,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    credential_id BYTEA NOT NULL UNIQUE,
    name TEXT NOT NULL,
    credential JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_used_at TIMESTAMPTZ
);

CREATE INDEX passkeys_user_id_idx ON passkeys (user_id);

-- WebAuthn state between the two requests of one exchange, used at most once.
CREATE TABLE passkey_ceremonies (
    id UUID PRIMARY KEY,
    state JSONB NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL
);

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

-- Shop orders have no table: they're derived from this history and live only in snapshots.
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

CREATE INDEX consumption_history_shop_trips_idx
    ON consumption_history (shop_id, user_id, basket_id, sequence);

CREATE INDEX consumption_history_basket_idx
    ON consumption_history (basket_id, sequence DESC);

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
    entity_type entity_type NOT NULL,
    entity_id UUID NOT NULL,
    operation change_operation NOT NULL,
    version BIGINT NOT NULL,
    snapshot JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX sync_changes_user_cursor_idx ON sync_changes (user_id, cursor);

-- Finds a shop's latest snapshot, where its order lives.
CREATE INDEX sync_changes_entity_cursor_idx ON sync_changes (entity_id, cursor DESC);
