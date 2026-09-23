# Backend (Rust / Axum / Postgres)

Command-sourcing sync backend. No conventional REST CRUD for baskets/shops/items —
mutations are typed commands over `POST /sync`, reads are an incremental change-log pull
over `POST /sync/changes`. Wire format is protobuf (`contracts/shopping_sync.proto`),
generated into `src/api/protocol.rs` at build time (`build.rs`). The only plain
JSON/REST endpoints are auth (`/auth/*`), item search (`/items/*`) and debug views
(`/debug/*`).

## Layers

Strict `api → domain → infrastructure`, with shared data types in `entities/`. Keep every
new feature split this way; don't put queries in a domain handler.

- **`api/`** is the entrypoint: axum handlers, serde request/response DTOs (with a `From<entity>`
  per response), the protobuf wire contract (`api/protocol.rs`) and its mapping
  (`api/command_sync.rs`), plus middleware (`api/middleware/`). It translates wire
  formats into domain language and back. No SQL, no business rules. Malformed input is
  rejected here: `to_domain` turns an invalid command id or entity id, or a missing
  payload, into the `invalid_*`/`missing_command` rejections, which are never stored in
  `processed_commands`. That's safe because they're deterministic.
- **`domain/`** holds business logic plus the repository traits (ports) it depends on
  (`AuthRepository`, `CommandRepository`/`CommandUnitOfWork`, `ItemRepository`,
  `OrderingInsightsRepository`). No `sqlx`, protobuf or serde. Traits use `async-trait` and
  are injected as `Arc<dyn …>`, and failures surface as `domain::error::StorageError`.
  A `CommandUnitOfWork` (`domain/command/repository.rs`) is one command's transaction.
  It only hands out small per-concern repositories that share that transaction:
  `processed_commands()`, `baskets()`, `basket_items()`, `shops()`, `catalog()`,
  `ordering()` and `change_log()`. Add new persistence needs to the fitting one, or add a
  new accessor, rather than growing one big interface. `CommandRepository::begin` is
  documented to hold the per-user lock until commit.
- **`infrastructure/postgres/`** has the `Pg*` implementations of those traits, all the
  SQL, pool setup and migrations (`connect`). `PgCommandUnitOfWork` implements every
  command repository trait itself, one `impl` per file under `infrastructure/postgres/command/`,
  so each accessor just returns `self`. The stored JSON shapes of
  `sync_changes.snapshot` (`command/change_log.rs`) and `processed_commands.outcome`
  (`command/processed_commands.rs`) are private serde structs. Keep their field names stable, since existing
  rows are read back through them.
- **`entities/`** holds plain domain data types (`Command`, `CommandOutcome`/`RejectionCode`,
  snapshots, `Change`, ordering types, users) shared by all three layers.
- `di.rs` wires the `Pg*` repositories into the domain handlers. Integration tests do the
  same through the `tests/common` helpers (`command_handler(&pool)` etc.).

## Sync model

- `CommandEnvelope` (client → server): one of `CreateBasket`/`DeleteBasket`/
  `CreateShop`/`DeleteShop`/`AddBasketItem`/`RemoveBasketItem`/`ConsumeBasketItem`. Each
  mutating command carries an `expected_version`/`expected_basket_version` for optimistic
  concurrency; a mismatch is rejected as `version_conflict`, never merged.
- Idempotency: `processed_commands (user_id, command_id)` dedupes retried commands and
  replays the stored outcome — see `Handler::execute` in `domain/command/mod.rs`.
- Every command transaction (`PgCommandRepository::begin`) opens by taking `pg_advisory_xact_lock(hashtextextended(user_id::text, 0))`,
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

## Sync notifications

`GET /sync/events` (`api/sync_events.rs`) is a WebSocket that pokes a user's connected
clients so they pull right away instead of on their next poll. It only ever says "something
changed". **Pulling stays the only data path**, so a lost poke, dropped socket or server
restart loses nothing.

- **Protocol:** JSON text frames. The client's first message is `{"type":"auth","session_id":…}`,
  because browsers can't set the session header on a WebSocket handshake and a query
  parameter would end up in logs. The server closes the socket without valid auth within 10s.
  It subscribes **before** answering `ready`, and the client pulls on `ready`, so nothing
  committed in between is missed. After that the server sends `changed` and a `heartbeat`
  every 50s, which stays below common 60s proxy idle timeouts and lets clients detect dead
  sockets. The route sits outside `auth_middleware` for this reason.
- **Publishing:** `command::Handler::execute` publishes via the `ChangeNotifier` port
  (`domain/notification.rs`) **after commit**, and only for newly accepted commands. Replays
  and rejections change nothing, and a rolled-back command never pokes. Tested with a
  recording fake in `tests/command_pipeline.rs`.
- **Delivery:** `InProcessChangeNotifier` (`infrastructure/notification.rs`) is a per-user
  `tokio::sync::broadcast`, so it only reaches clients connected to the **same process**.
  Running more than one backend instance would need a shared channel (e.g. Postgres
  `LISTEN/NOTIFY`) behind the same port.
- **Deployment:** any reverse proxy in front must forward WebSocket upgrades and allow idle
  reads longer than 50s. Otherwise clients silently fall back to 30s polling.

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

- On `ConsumeBasketItem` (`domain/command/mod.rs`, `Command::ConsumeBasketItem` arm of `apply`), after
  recording the `consumption_history` row: look up the previous item consumed *in the
  same basket* (ordered by `consumption_history.sequence`, a `BIGSERIAL` added
  specifically because `consumed_at` alone can tie), and upsert-increment an edge in
  `shop_item_transitions(shop_id, from_item_id, to_item_id, weight)`. Transitions
  aggregate across every basket that's ever visited that shop, not just the current one.
- `resolve_shop_order` (`domain/command/mod.rs`) then re-solves that shop's graph — `domain/graph.rs`,
  a ported version of a deleted prototype's heuristic
  (`git show ca4005b -- backend/src/domain/graph.rs`): randomized multi-start local
  search (shuffle, repeatedly swap adjacent triples in a sliding window if it improves
  the window's score, keep the best-scoring restart). The node set passed in is built
  explicitly (every item in the shop's transitions, unioned with the item just
  consumed) rather than taken from the edge map's keys, so an item with only outgoing
  edges — or a shop's very first-ever consumption, with no edge at all yet — still gets
  a position; the original prototype's `graph.keys()` approach silently dropped those.
- The result goes straight into a new shop snapshot: the version is bumped and a change-log
  entry appended exactly like any other mutation, so the new order reaches clients through
  the same pull mechanism as everything else, with no new sync surface. **That snapshot in
  `sync_changes` is the only stored copy of the order.** There's deliberately no order table
  (migration `0004` dropped `shop_item_order`), because clients only ever receive the
  snapshot. The debug view reads the order from the shop's latest snapshot too, so it shows
  exactly what clients have.
- Because `items.id` is global, seeding a new shop's graph from an existing one (to
  jump-start ordering) would just be copying `shop_item_transitions` rows with `shop_id`
  swapped — no identity-mapping step needed. Not built; not asked for yet.
- Tests: `backend/tests/graph_ordering.rs`. Deliberately does not assert the solver
  found the "best" order (it's a randomized heuristic; asserting exact optimal output
  would make the suite flaky) — instead tests the deterministic plumbing around it:
  edge weights recorded/reinforced correctly, the node-set-completeness fix above, and
  that `pull_changes` carries the updated order.

## Debug views

Users with `users.is_debug` (migration `0003`, granted by hand in SQL — no admin UI) can
read ordering internals: `GET /debug/shops/{id}/graph` (solved order, transition edges,
`graph::total_score` of the stored order) and `GET /debug/baskets/{id}/consumptions`
(recent `consumption_history`, newest first). Deliberately separate read endpoints rather
than extra fields on sync: snapshots are persisted into the append-only change log, so
debug data there would be written for every user and bump versions on every weight
change. `auth_middleware` puts `is_debug` into `AuthState` (read per request, so a grant
takes effect without re-login), and `require_debug` answers `404` for everyone else so
the endpoints aren't advertised. Still owner-scoped like `/items/*`, and item names come
from the user's own `basket_items.display_name`, never the global `items` row.
`GET /auth/me` exposes the flag to the client. Code: `domain/debug.rs`, `api/debug.rs`,
`infrastructure/postgres/debug.rs`;
tests: `tests/debug_views.rs`.

## Logging

`tracing` with a configurable `format` (`json`/`compact`/`pretty`/`yaml`) and `level` in
`config/*.yaml`. `yaml` (`libs/log_format.rs`) is a custom formatter that pretty-prints
JSON-shaped field values as block scalars instead of one escaped line — used in
`config/dev.yaml` (`level: debug`, needed to see request/response bodies). Auth endpoints
log redacted request/response bodies via `api/middleware/logging.rs`; the protobuf sync
endpoints log their decoded structs directly in the handler instead, since raw protobuf
bytes aren't human-readable.

## Known gaps

- No unique constraint on `(owner_id, name)` for baskets or shops — a user can create two
  baskets with the same name.
