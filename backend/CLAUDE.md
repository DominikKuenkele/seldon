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
- Every command transaction opens by taking `pg_advisory_xact_lock(hashtextextended(user_id::text, 0))`,
  serializing one user's commands across however many devices they run for the lifetime
  of the transaction. Without it, two concurrent commands from the same user could both
  read the same `expected_version` before either commits (both getting accepted instead
  of the second being rejected as `version_conflict`), and their `sync_changes` rows
  (cursor is allocated at INSERT time, not commit time) could commit out of order,
  permanently skipping one from a client that already advanced past the higher cursor.
  Scoped per-user rather than global since `pull_changes` only ever orders/filters
  within one `user_id`.
- Every accepted mutation increments the entity's `version`, rebuilds a full JSON
  snapshot, and appends a row to `sync_changes`, keyed by a global per-user cursor (not a
  timestamp — avoids clock-skew/tie problems). Clients pull with `after_cursor` and
  always receive full snapshots, never diffs.
- `basket_id`/`shop_id`/`basket_item_id` are client-generated UUIDs (offline-safe, no
  round-trip needed to mint them). `items.id` is not client-chosen — see below.

## Item identity

`items` is one global table with no `owner_id` — "Milk" is the same row for every user
and every basket, so identity/dedup happens server-side once, cheaply. Visibility is a
separate concern from that shared identity: nothing about `items` being global should
ever be observable to a user. The client never creates an `items` row, it sends a plain
name string in `AddBasketItem`, and the server upserts on `canonical_name` (trim +
lowercase + collapse whitespace, `libs/text.rs`), returning whichever id already
exists — silently, without revealing that another user already had it. That alone is
enough for correctness under offline/multi-device use — no client-side deterministic ID
hashing is needed for two devices to converge on the same item.

- Matching is exact-canonical-name only: "Tomatos" and "Tomatoes" are different items.
  The mitigation is `GET /items/search?q=` driving autocomplete client-side — steering
  users onto an existing spelling is cheaper than reconciling diverged history after
  the fact.
- `GET /items/search` and `DELETE /items/{id}` (`domain/item.rs`) are scoped to the
  requesting user's own usage, not the global catalog: search only ever suggests items
  the user has a `basket_items` row for (active or historical) through a basket they
  own — an item only some other user has used is never surfaced. `DELETE` never
  touches the global `items` row; it hard-deletes the *requesting user's own*
  historical `basket_items` rows for that item (`409 InUse` if still active on one of
  their lists), which cascades away their own `consumption_history` for it — accepted
  tradeoff, so its learned ordering starts over if they re-add it later. Other users
  and the global catalog are never affected either way.

## basket_items lifecycle

Soft-deleted via `removed_at`, never hard-deleted. Re-adding an item that was previously
removed/consumed **reactivates** the existing row instead of inserting a new one, so
`consumption_history` (and future graph edges) stay keyed on one stable `basket_item_id`
per (basket, item) slot rather than fragmenting across a new id every cycle. The
reactivated row adopts the *client's* freshly-generated `basket_item_id` (the id in the
`AddBasketItem` command), not the old row's id — `consumption_history.basket_item_id`
has an `ON UPDATE CASCADE` foreign key (migration `0002`) specifically so this id change
propagates instead of being blocked. This keeps the client and server always in
agreement on the id of an item the client just optimistically added; the client has no
other way to learn a server-assigned id until a full `pull_changes` snapshot. `added_at`
is also reset on reactivation, so the item re-sorts to the end like a genuine fresh add
instead of resurrecting its original position. Uniqueness is a partial index —
`(basket_id, item_id) WHERE removed_at IS NULL` — only one *active* row per item per
basket; history can pile up underneath it. A second partial index on the opposite
predicate (`WHERE removed_at IS NOT NULL`) backs the reactivation lookup itself.

## Ordering feature

Auto-sorts each shop's item list in the order items are usually bought there, learned
from `consumption_history`. Built server-side, deliberately — the graph aggregates
consumption events across however many devices a user has, so computing it per-device
would mean syncing the full event log to every device and risking devices converging on
different results depending on sync timing, the exact class of problem the
command-sourcing model exists to avoid. The client's only job is applying an
already-solved result (see `frontend/CLAUDE.md`); no graph logic runs on-device.

- On `ConsumeBasketItem` (`domain/command.rs`, `Command::ConsumeBasketItem` arm), after
  recording the `consumption_history` row: look up the previous item consumed *in the
  same basket* (ordered by `consumption_history.sequence`, a `BIGSERIAL` added
  specifically because `consumed_at` alone can tie), and upsert-increment an edge in
  `shop_item_transitions(shop_id, from_item_id, to_item_id, weight)`. Transitions
  aggregate across every basket that's ever visited that shop, not just the current one.
- `Handler::resolve_shop_order` then re-solves that shop's graph — `domain/graph.rs`,
  a ported version of a deleted prototype's heuristic
  (`git show ca4005b -- backend/src/domain/graph.rs`): randomized multi-start local
  search (shuffle, repeatedly swap adjacent triples in a sliding window if it improves
  the window's score, keep the best-scoring restart). The node set passed in is built
  explicitly (every item in the shop's transitions, unioned with the item just
  consumed) rather than taken from the edge map's keys, so an item with only outgoing
  edges — or a shop's very first-ever consumption, with no edge at all yet — still gets
  a position; the original prototype's `graph.keys()` approach silently dropped those.
- The result is written to `shop_item_order(shop_id, item_id, position)`, then the shop's
  version/snapshot/change-log entry is bumped exactly like any other mutation
  (`increment_shop_version`/`shop_snapshot`, mirroring the basket equivalents), so the
  new order reaches clients through the same pull mechanism as everything else — no new
  sync surface.
- Because `items.id` is global, seeding a new shop's graph from an existing one (to
  jump-start ordering) would just be copying `shop_item_transitions` rows with `shop_id`
  swapped — no identity-mapping step needed. Not built; not asked for yet.
- Tests: `backend/tests/graph_ordering.rs`. Deliberately does not assert the solver
  found the "best" order (it's a randomized heuristic; asserting exact optimal output
  would make the suite flaky) — instead tests the deterministic plumbing around it:
  edge weights recorded/reinforced correctly, the node-set-completeness fix above, and
  that `pull_changes` carries the updated order.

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
- The ordering feature's backend is built, but nothing applies the result client-side
  yet — see "Known gaps" in `frontend/CLAUDE.md`.
