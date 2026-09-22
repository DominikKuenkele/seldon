# Backend (Rust / Axum / Postgres)

Command-sourcing sync backend. No conventional REST CRUD for baskets/shops/items —
mutations are typed commands over `POST /sync`, reads are an incremental change-log pull
over `POST /sync/changes`. Wire format is protobuf (`contracts/shopping_sync.proto`),
generated into `src/entities/protocol.rs` at build time (`build.rs`). The only plain
JSON/REST endpoints are auth (`/auth/*`) and item search (`/items/*`).

## Sync model

- `CommandEnvelope` (client → server): one of `CreateBasket`/`DeleteBasket`/
  `CreateShop`/`DeleteShop`/`AddBasketItem`/`RemoveBasketItem`/`ConsumeBasketItem`. Each
  mutating command carries an `expected_version`/`expected_basket_version` for optimistic
  concurrency; a mismatch is rejected as `version_conflict`, never merged.
- Idempotency: `processed_commands (user_id, command_id)` dedupes retried commands and
  replays the stored outcome — see `Handler::execute` in `domain/command.rs`.
- Every accepted mutation increments the entity's `version`, rebuilds a full JSON
  snapshot, and appends a row to `sync_changes`, keyed by a global per-user cursor (not a
  timestamp — avoids clock-skew/tie problems). Clients pull with `after_cursor` and
  always receive full snapshots, never diffs.
- `basket_id`/`shop_id`/`basket_item_id` are client-generated UUIDs (offline-safe, no
  round-trip needed to mint them). `items.id` is not client-chosen — see below.

## Item identity

`items` is one global table with no `owner_id` — "Milk" is the same row for every user
and every basket. Identity is resolved server-side only: the client never creates an
`items` row, it sends a plain name string in `AddBasketItem`, and the server upserts on
`canonical_name` (trim + lowercase + collapse whitespace, `libs/text.rs`), returning
whichever id already exists. That alone is enough for correctness under offline/
multi-device use — no client-side deterministic ID hashing is needed for two devices to
converge on the same item.

- Matching is exact-canonical-name only: "Tomatos" and "Tomatoes" are different items.
  The mitigation is `GET /items/search?q=` (prefix match on `canonical_name`) driving
  autocomplete client-side — steering users onto an existing spelling is cheaper than
  reconciling diverged history after the fact.
- `DELETE /items/{id}` refuses rather than cascades: `409` if an active `basket_items`
  row references it ("still on a list"), `409` if only removed/historical rows do
  (deleting would orphan `consumption_history`), `204` only if truly never used.

## basket_items lifecycle

Soft-deleted via `removed_at`, never hard-deleted. Re-adding an item that was previously
removed/consumed **reactivates** the existing row (same id) instead of inserting a new
one, so `consumption_history` (and future graph edges) stay keyed on one stable
`basket_item_id` per (basket, item) slot rather than fragmenting across a new id every
cycle. Uniqueness is a partial index —
`(basket_id, item_id) WHERE removed_at IS NULL` — only one *active* row per item per
basket; history can pile up underneath it.

## Ordering feature (designed, not yet built)

Goal: auto-sort each shop's item list in the order items are usually bought there,
learned from `consumption_history`.

- `consumption_history` is currently write-only — one row per `ConsumeBasketItem`,
  nothing reads it yet.
- Plan: on consume, look up the previous item consumed *in the same basket* (needs a
  `sequence BIGSERIAL` added to `consumption_history` for unambiguous ordering — the
  existing `consumed_at` alone can tie), and increment an edge in a new
  `shop_item_transitions(shop_id, from_item_id, to_item_id, weight)` table. Re-solve that
  shop's graph — port the window-swap local-search heuristic from the deleted prototype
  (`git show ca4005b -- backend/src/domain/graph.rs`) — and write the result into the
  already-existing-but-unused `shop_item_order(shop_id, item_id, position)` table, then
  bump the shop's version/snapshot/change-log entry like any other mutation.
- Because `items.id` is global, seeding a new shop's graph from an existing one (to
  jump-start ordering) is just copying `shop_item_transitions` rows with `shop_id`
  swapped — no identity-mapping step needed, as long as item identity stays canonical.

## Logging

`tracing` with a configurable `format` (`json`/`compact`/`pretty`/`yaml`) and `level` in
`config/*.yaml`. `yaml` (`libs/log_format.rs`) is a custom formatter that pretty-prints
JSON-shaped field values as block scalars instead of one escaped line — used in
`config/dev.yaml` (`level: debug`, needed to see request/response bodies). Auth endpoints
log redacted request/response bodies via `middleware/logging.rs`; the protobuf sync
endpoints log their decoded structs directly in the handler instead, since raw protobuf
bytes aren't human-readable.

## Known gaps

- No unique constraint on `(owner_id, name)` for baskets or shops — a user can create two
  baskets with the same name.
- The ordering feature above.
