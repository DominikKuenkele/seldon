# Backend (Rust / Axum / Postgres)

Command-sourcing sync backend. No conventional REST CRUD for baskets/shops/items —
mutations are typed commands over `POST /sync`, reads are an incremental change-log pull
over `POST /sync/changes`. Wire format is protobuf (`contracts/seldon_sync.proto`),
generated into `src/api/protocol.rs` at build time (`build.rs`). The only plain
JSON/REST endpoints are auth (`/auth/*`), item search (`/items/*`) and debug views
(`/debug/*`).

## Layers

Strict `api → domain → infrastructure`, with shared data types in `entities/`. Keep every
new feature split this way; don't put queries in a domain handler.

- **`api/`** is the entrypoint: axum handlers, serde request/response DTOs (with a `From<entity>`
  per response), the protobuf wire contract (`api/protocol.rs`) and its mapping
  (`api/command_sync.rs`), plus middleware (`api/middleware/`). It translates wire
  formats into domain language and back. No SQL, no business rules. Handlers return
  `ApiResult<…>` and use `?`: each domain error has one `From<…> for ApiError`
  (`StorageError` → 500), so no handler matches on errors itself. Malformed input is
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
  documented to hold the global command lock until commit.
- **`infrastructure/postgres/`** has the `Pg*` implementations of those traits, all the
  SQL, pool setup and migrations (`connect`). `PgCommandUnitOfWork` implements every
  command repository trait itself, one `impl` per file under `infrastructure/postgres/command/`,
  so each accessor just returns `self`. The stored JSON shapes of
  `sync_changes.snapshot` (`command/change_log.rs`) and `processed_commands.outcome`
  (`command/processed_commands.rs`) are private serde structs. Keep their field names stable, since existing
  rows are read back through them.
- **`entities/`** holds plain domain data types (`Command`, `CommandOutcome`/`RejectionCode`,
  snapshots, `Change`, ordering types, users, auth results like `Session`) shared by all
  three layers. Only a domain function's own input parameters (`OidcLogin`, `Proof`) and
  algorithm internals (`graph::Trip`) stay in `domain/`.
- **`libs/`** holds general helpers with no business meaning: hashing, tokens and random
  values (`crypto.rs`), argon2 (`password.rs`), TOTP (`totp.rs`), clock (`time.rs`), text
  normalization (`text.rs`), the log formatter. The domain keeps the rules on top (code
  formats, the timing-safe decoy check), but doesn't import crypto crates itself.
- Command handling: `domain/command/mod.rs` is the handler (dedup, lock, notify);
  `apply.rs` applies one command, one method per command on `Applying`.
- `di.rs` wires the `Pg*` repositories into the domain handlers. Integration tests do the
  same through the `tests/common` helpers (`command_handler(&pool)` etc.).

## Sync model

- `CommandEnvelope` (client → server): one of `CreateBasket`/`DeleteBasket`/
  `CreateShop`/`DeleteShop`/`AddBasketItem`/`RemoveBasketItem`/`ConsumeBasketItem`. Each
  mutating command carries an `expected_version`/`expected_basket_version` for optimistic
  concurrency; a mismatch is rejected as `version_conflict`, never merged.
- Idempotency: `processed_commands (user_id, command_id)` dedupes retried commands and
  replays the stored outcome — see `Handler::execute` in `domain/command/mod.rs`.
- Every command transaction (`PgCommandRepository::begin`), and every sharing change,
  opens by taking one **global** advisory lock (`pg_advisory_xact_lock(COMMAND_LOCK_KEY)`),
  serializing all command transactions. A command appends to the change log of every
  member of the entity it touches, so it writes into other users' logs. Without one
  lock covering all of them:
  - two transactions could append to the same log and commit out of cursor order,
    since the cursor is allocated at INSERT time, not commit time. That permanently
    skips an entry for a client that already advanced past the higher cursor;
  - two members could both read the same `expected_version` and both get accepted.

  Pulls, search and debug reads don't take the lock. A global lock is simple and
  plenty at family scale; per-entity locking would be the upgrade path if it ever
  becomes a bottleneck.
- Every accepted mutation increments the entity's `version`, rebuilds a full JSON
  snapshot, and appends it to `sync_changes` **once per current member** (see "Sharing").
  Each row has its recipient's own cursor, which is a sequence number, not a timestamp,
  so there are no clock-skew or tie problems. Clients pull their own log with
  `after_cursor` and always receive full snapshots, never diffs.
- `basket_id`/`shop_id`/`basket_item_id` are client-generated UUIDs (offline-safe, no
  round-trip needed to mint them). `items.id` is not client-chosen — see below. An id
  that already exists anywhere (another user's, or deleted) is rejected as `id_conflict`,
  checked before the insert; the global lock makes that race-free, and the transaction
  never hits a key violation.
- **Limits:** basket, shop and item names 1–200 characters (`invalid_name` /
  `invalid_item_name`), at most 500 commands per push (`413`), 1 MiB per request body,
  16 KiB per WebSocket message. Guests can push too, so these are what keep an anonymous
  client from bloating the shared catalog.

## Language and error codes

The backend never builds user-facing text; the app translates everything.
- **JSON errors** are stable codes in `{"error": "<code>"}`, e.g. `invalid_credentials`,
  `user_not_found`, `unauthorized`, `rate_limited`. Every handler and middleware returns
  them through `api::error::ApiError`, which also logs them, once, at the border: 5xx at
  `error` with the internal cause (only in the logs; the body says `internal_error` plus a
  `reference`), 429 at `warn`, other 4xx at `info` with the code. Every response carries
  `X-Trace-Id` (exposed to browsers): the trace id when traces are exported, else a random
  request id, so a reference from a user leads to the trace and log lines.
- **Command rejections** carry `rejection_code`; `rejection_message` is English debug text
  only. New rejections are logged at `info` (`command rejected`, with code and reason);
  replays aren't.
- **`users.language`** (`NULL` = follow the device) is the account's display language. It's
  returned by `GET /auth/me` and set via `PUT /auth/me/language`. The backend only
  sanity-checks the tag; which languages exist is up to the app.
- **Server-built text** (none yet, e.g. future emails) should use the account language,
  else the request's `Accept-Language` (sent on every request), else English.

## Accounts and sessions

Code: `domain/auth/` (flows), `domain/account.rs` (guest merge and cleanup),
`domain/auth/{repository,ports}.rs` (the traits), `infrastructure/postgres/auth/` (one file
per repository trait), `infrastructure/oidc.rs`, `infrastructure/mail.rs`,
`api/auth/{mod,dto}.rs`, `api/middleware/{auth,rate_limit}.rs`.

- **Three kinds of user** (`users.kind`), each with exactly one way in, never linked:
  - `anonymous`: a guest. `POST /auth/guest` creates the user and its session in one
    transaction. Guests can't share (`403 login_required`).
  - `direct`: email-verified (sign-up proves the address), unique among direct users only.
    It must always be able to sign in (`WaysIn::can_sign_in`): **at least one passkey**
    (two factors on its own), **or a password plus the authenticator app**. A password with
    only a passkey also qualifies, via the passkey. Recovery codes always exist.
    Credentials live in `password_credentials`, `totp_credentials`, `passkeys` and
    `recovery_codes`.
  - `oidc`: a login at a configured provider (`auth.oidc_providers`), keyed by
    `oidc_identities (issuer, subject)`. Same email as a direct user still means a
    different user.
- **Direct sign-up**; the account only exists after the last step, so an abandoned sign-up
  never blocks an email:
  1. `POST /auth/register {email}` always answers `202 {registration_id}`. A new address
     gets a 6-digit code; an address that already has an account gets an "account exists"
     email instead, and its registration waits for a code nobody receives. So only the
     owner learns whether an account exists (L1). The user id is chosen here (the guest's
     own when upgrading), since a passkey made during sign-up is bound to it.
  2. `POST /auth/register/email {registration_id, code, password?}`. No password means a
     passkey-only account.
  3. Either `POST /auth/register/passkey/{start,finish}`, or, only with a password,
     `POST /auth/register/authenticator` then `POST /auth/register/confirm {code}` with a
     TOTP code. Both create the user in one transaction with its credentials and return a
     session plus 10 recovery codes (shown once).
- **Direct login with a password** is always two steps: `POST /auth/login` returns a
  `challenge_id`, and `POST /auth/login/confirm` takes a TOTP or recovery code, or
  `POST /auth/login/passkey/{start,finish}` a passkey. Passkey-only accounts have no
  password, so a password login fails for them like any wrong password. A TOTP
  time step and each recovery code work once. Unknown emails still spend a password hash,
  so timing doesn't reveal accounts. Five wrong codes end a pending step.
- **"Can't sign in?"** (password reset) needs the emailed code **and** a TOTP or recovery
  code, so a taken-over mailbox alone can't take over the account. The new password is
  optional: without one it just signs in, so a passkey-only account that lost its devices
  can add a new passkey. `POST /auth/password-reset {email}` always
  answers `202 {reset_id}`; only an existing direct account gets a code (`password_resets`,
  `user_id` NULL otherwise). `POST /auth/password-reset/confirm {reset_id, email_code,
  second_factor, new_password?}` sets the password if given, ends every session and
  signs this device in. Five wrong tries end the reset. Losing both the authenticator and the
  recovery codes needs an admin.
- **Passkeys and FIDO2 keys** (`domain/auth/passkey.rs`, `webauthn-rs`), for direct
  accounts:
  - **Passwordless:** `POST /auth/passkey/login/{start,finish}`. Keys are registered as
    discoverable, so the device finds the account itself; user verification (PIN,
    biometrics) makes it two factors on its own.
  - **As the second factor** instead of TOTP, after the password:
    `POST /auth/login/passkey/{start,finish}` with the login `challenge_id`.
  - Each exchange keeps the library's state in `passkey_ceremonies`, taken exactly once.
    The key's signature counter is updated on every use.
  - **Config** `auth.passkeys`: `rp_id` is the domain the keys are bound to (they can't
    move later), `origins` the web origins plus `android:apk-key-hash:<hash>` per app
    signature (each key the APK is signed with, e.g. yours and F-Droid's). `android_apps` feeds `/.well-known/assetlinks.json`, which Android checks at
    `https://<rp_id>/.well-known/assetlinks.json`. Dev uses `rp_id: localhost`, which
    browsers allow over http; Android needs the real domain.
- **Security settings** (`domain/auth/security.rs`): `GET /auth/me/security` shows what the
  account has. Every change needs a **proof** in the request: `{password, code}` (code: TOTP
  or recovery code), or `{ceremony_id, credential}` answering `POST /auth/me/reauthenticate`
  with a passkey. Set or change the password (`POST /auth/me/password`), set up or switch
  the app (`POST /auth/me/authenticator` + `…/confirm`), add passkeys
  (`POST /auth/me/passkeys/{start,finish}`), and remove any of them
  (`…/password/remove`, `…/authenticator/remove`, `…/passkeys/{id}/remove`). A removal
  that would break the sign-in rule answers `409 last_way_in`; the check and the delete run
  in one transaction holding the user row's lock (`remove_credential`), so two removals at
  once can't together lock the account out. Changes end every other
  session.
- **Changing the email** (direct accounts, `domain/auth/security.rs`):
  `POST /auth/me/email {proof, email}` answers `202 {change_id}` and emails a code to the
  new address, or an "account exists" email if a direct account already has it, like
  sign-up (L1). `POST /auth/me/email/confirm {change_id, code}` switches it, tells the old
  address, and ends every other session. Pending changes live in `email_changes`.
- **Deleting an account** (`domain/auth/deletion.rs`): `POST /auth/me/delete {proof?}`.
  Direct accounts need a proof; OIDC accounts and guests have nothing to prove it with, so
  the app confirms instead. It goes through `account::Handler::delete_user`, the same path
  as guest cleanup: the user leaves every basket and shop (whatever only they had is
  deleted, the others see the new member count), then the user row goes, cascading to
  credentials, sessions, purchase history and their change log.
- **OIDC** (the app is a public client with PKCE, like citadel): the device runs the
  provider's login page, then sends the code + verifier to `POST /auth/oidc/session`. The
  backend redeems it, verifies the ID token against the provider's JWKS (issuer,
  audience), and issues its own session. `GET /auth/oidc/providers` gives the client
  what it needs to start. `trust_email` treats a self-run provider's emails as verified;
  Authentik reports them all as unverified by default.
- **Sessions:** a random token sent as `Authorization: Bearer`; only its SHA-256 is stored.
  90-day idle timeout, extended on every use, no absolute end. Listed and revoked per
  device via `GET/DELETE /auth/me/sessions`. Changing the password
  (`POST /auth/me/password`) or the authenticator (`POST /auth/me/authenticator` +
  `…/confirm`, both need password + current code) ends every other session.
- **Guests upgrade** by signing up (the same user becomes `direct`, keeping id and data)
  or by signing in while sending their guest token. A first-time OIDC login upgrades the
  guest in place. Logging into an existing account merges: `account::Handler::merge_guest`
  moves memberships, consumption history and processed commands in one command-lock
  transaction, appends upserts so the account's devices see the moved entities, and deletes
  the guest.
- **Maintenance** (hourly, started in `webserver::start_webserver`): deletes idle sessions
  and expired pending steps (including unanswered passkey ceremonies), deletes guests without sessions (leaving their entities, which
  soft-deletes what only they had), and refreshes each OIDC identity's refresh token once a
  day. A refused refresh (user disabled or deleted at the provider) ends all their
  sessions; an unreachable provider changes nothing. Refresh tokens are stored AES-GCM
  encrypted with `auth.refresh_token_key`.
- **Rate limiting:** per client IP on the unauthenticated auth endpoints and the resend,
  `auth.requests_per_minute`. `X-Forwarded-For` only counts from a loopback or private
  peer, i.e. a reverse proxy.
- **Emails** (sign-up code, "account exists", reset code) are the one place the backend builds
  user-facing text (`infrastructure/mail.rs`, en/de), in the device's `Accept-Language`.
- **CORS:** only `application.web_origins` may call from a browser, with the
  `Authorization`, `Content-Type` and `Accept-Language` headers (a wildcard never covers
  `Authorization`). Dev allows the Flutter dev server on `localhost:8080`; the mobile apps
  don't need CORS.
- **Legal pages** (`api/legal/`): every deployment has its own Impressum and privacy
  policy, so the backend renders them at runtime (`minijinja`, templates in
  `api/legal/templates/`, HTML escaped) from `legal.operator` in the config plus what the
  code does: session and code lifetimes from `domain/auth`, the configured OIDC providers,
  whether telemetry is exported. The templates produce Markdown, with every config value
  escaped by a custom formatter. `GET /legal/imprint` (German) and `GET /legal/privacy?lang=`
  (de/en, else English) return that Markdown for `Accept: text/markdown` (what the app
  asks for) and otherwise HTML converted from it (`pulldown-cmark`, raw HTML shown as
  text, strict Content-Security-Policy), for readers outside the app such as store
  listings.
  `GET /legal` (public) lists them as paths for the app; `legal.imprint_urls` /
  `legal.privacy_urls` override them with the operator's own pages. Without an operator
  there are no pages. Startup fails while the operator still has `CHANGE_ME` or lacks a
  phone number or contact form (§ 5 DDG). `seldon --config-file <file> --legal-record`
  prints the Art. 30 record (Markdown) from the same facts. Update the templates whenever
  stored data, retention or processors change.
- **Local dev:** `task deps:up` starts Mailpit (SMTP :1025, inbox at
  http://localhost:8025) and a dev Authentik on :9000 (admin
  `akadmin`/`akadmin`), provisioned by `authentik/blueprints/seldon.yaml` with the public
  client `seldon-local-dev`.

## Sync notifications

`GET /sync/events` (`api/sync_events.rs`) is a WebSocket that pokes a user's connected
clients so they pull right away instead of on their next poll. It only ever says "something
changed". **Pulling stays the only data path**, so a lost poke, dropped socket or server
restart loses nothing.

- **Protocol:** JSON text frames. The client's first message is `{"type":"auth","token":…}`,
  because browsers can't set the `Authorization` header on a WebSocket handshake and a query
  parameter would end up in logs. The server closes the socket without valid auth within 10s.
  It subscribes **before** answering `ready`, and the client pulls on `ready`, so nothing
  committed in between is missed. After that the server sends `changed` after data changes,
  `profile_changed` after a profile change such as the language, and a `heartbeat`
  every 50s, which stays below common 60s proxy idle timeouts and lets clients detect dead
  sockets. The route sits outside `auth_middleware` for this reason. The session is
  checked again on every heartbeat and whenever the user's sessions change, so logout,
  revocation or idleness close the socket.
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

## Sharing

Baskets and shops have a **set of members** (`basket_members`, `shop_members`) with equal, full rights: edit, share further, remove any member, delete for everyone.
There's no owner and no roles. Membership is the only access rule: every basket and shop
query checks it.

- **Managing members** happens through online-only REST in `api/sharing.rs` and
  `domain/sharing.rs`, under the same global lock and change logs as commands:
  - `GET /{baskets|shops}/{id}/members`
  - `POST …/members` with `{email}`
  - `DELETE …/members/{user_id}`
  - `GET /sharing/contacts`: everyone who shares a live basket or shop with you and can
    be shared with (verified email), for one-tap suggestions. It reveals no one you
    couldn't already see in a member list.

  People are added by email, and only **verified** emails match: every direct user (sign-up
  proves the address), and OIDC users whose provider vouches for it. If several users match
  (one person with a direct and an OIDC login), all of them become members. An unknown
  or unverified email answers `404 {"error":"user_not_found"}`, which does confirm to an
  authenticated member whether an email is registered.
- **Fan-out:** every change to a basket or shop is appended to each current member's log
  (`append_for_members`), and every recipient gets a live-update poke after commit.
  - Snapshots carry `member_count`, so clients know whether something is shared, even
    offline.
  - **Adding a member** sends every member, including the new one, an upsert of the
    current state with the new count. The version isn't bumped, since no command
    depends on the count.
  - **Removing a member** sends the removed member a delete, and the remaining members
    an upsert with the new count. The client already hides entities on delete and
    revives them on a later upsert.
  - Sharing changes aren't client commands: their log rows get a fresh `command_id` and
    aren't deduplicated.
- **Delete vs. leave:** `DeleteBasket`/`DeleteShop` by any member deletes it for
  everyone, and every member's log gets the delete. Removing yourself is leaving. When the
  last member leaves, the entity is soft-deleted.
- **Scope:** sharing a basket doesn't share any shop, and vice versa. Consuming requires
  membership in both the basket and the shop.
- **Current shop order:** it lives only in snapshots, so sharing a shop reads the latest
  one by entity (`ShopRepository::snapshot`, backed by the `sync_changes (entity_id,
  cursor)` index).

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
- `GET /items/search` and `DELETE /items/{id}` (`domain/item.rs`) are scoped to what
  the requesting user can **access**, never the global catalog.
  - **Search** suggests items only from baskets the user is a member of, active or
    historical, which includes everything ever bought from them. It deliberately
    doesn't draw on shared shops' graphs: an item another member bought from a basket
    the user can't access is never suggested. Names come from those `basket_items`
    rows (most recent first), never `items.display_name`, which keeps the first
    creator's spelling.
  - **`DELETE`** never touches the global `items` row. It hard-deletes the item's
    historical `basket_items` rows in the user's baskets (`409 InUse` if it's still
    active in one), which cascades away that `consumption_history`. In a shared basket
    that affects every member, consistent with full rights. Its learned ordering
    starts over if the item is re-added.

## basket_items lifecycle

Soft-deleted via `removed_at`, never hard-deleted. Re-adding an item that was previously
removed/consumed **reactivates** the existing row instead of inserting a new one, so
`consumption_history` stays keyed on one stable `basket_item_id`
per (basket, item) slot rather than fragmenting across a new id every cycle. The
reactivated row adopts the *client's* freshly-generated `basket_item_id` (the id in the
`AddBasketItem` command), not the old row's id — `consumption_history.basket_item_id`
has an `ON UPDATE CASCADE` foreign key specifically so this id change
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

- **Only history is stored.** Each `ConsumeBasketItem` appends a row to
  `consumption_history`; there's no graph table. `resolve_shop_order`
  (`domain/command/mod.rs`) then re-derives the whole shop's order from that history
  (`graph::learned_order`), so changing how history is interpreted never needs a data
  migration.
- **One order per shop**, shared by everyone: every basket and every member that ever
  shopped there feeds it.
- **Trips** (`graph::trips`): the shop's consumptions, grouped by user and basket in
  `sequence` order (a `BIGSERIAL`, because timestamps can tie), split where two purchases
  are more than 45 minutes apart (`TRIP_GAP`).
  - Per user, so two members splitting up the store while shopping one shared basket
    are two trips instead of one interleaved one.
  - Two people shopping at once on the **same account** still interleave; that's the
    accepted trade-off.
- **Precedences** (`graph::weights`): within a trip, every earlier item counts once as
  "before" every later one, not only direct neighbours. So a trip that skips an aisle
  still says something about the aisles it did visit.
- **Solver** (`graph::solve`), the precedence model from the prototype
  (`../shopping-prototype`): from 20 seeded random starts, swap neighbours while the
  reverse precedence outweighs the current one, and keep the order with the fewest
  conflicts (`graph::conflicts`: total weight of precedences the order breaks). The
  nodes are every item ever consumed at the shop, sorted by id, so the fixed seeds give
  the same order across restarts.
- **Decay** (`ordering.half_life_trips`, 20): a trip counts half once that many newer
  trips at the shop followed it, so a changed route takes over after about that many
  consistent trips. `graph::decay_rate` turns it into a per-trip factor. Leaving it out
  never forgets; the tests do that so expected weights stay whole numbers. Weights and
  conflicts are therefore decimals.
- **Consumption time.** `consumption_history.consumed_at` is when the shopper ticked the
  item off, taken from the command's `client_timestamp_ms`, so an offline trip pushed
  later still splits correctly. It falls back to server time when missing or in the
  future (`consumed_at_or_now`).
- The result goes straight into a new shop snapshot: the version is bumped and a change-log
  entry appended exactly like any other mutation, so the new order reaches clients through
  the same pull mechanism as everything else, with no new sync surface. **That snapshot in
  `sync_changes` is the only stored copy of the order.** There's deliberately no order
  table, because clients only ever receive the snapshot. The debug view reads the order from the shop's latest snapshot too, so it shows
  exactly what clients have.
- Because `items.id` is global, seeding a new shop's order from an existing one (to
  jump-start ordering) needs no identity mapping. Not built; not asked for yet.
- Tests: `domain/graph.rs` unit-tests trip splitting, pair counting and the solver
  (a permutation, determinism, a 30-item route learned from partial trips, the majority
  outweighing a detour, recent trips outweighing a faded habit). `backend/tests/graph_ordering.rs` covers the plumbing (trips per
  shopper, basket and shop, the pause, node-set completeness, the order reaching pulls).

## Debug views

Users with `users.is_debug` (granted by hand in SQL — no admin UI) can
read ordering internals: `GET /debug/shops/{id}/graph` (solved order, the precedences
derived from history, and the `conflicts` of the stored order) and `GET /debug/baskets/{id}/consumptions`
(recent `consumption_history`, newest first). Deliberately separate read endpoints rather
than extra fields on sync: snapshots are persisted into the append-only change log, so
debug data there would be written for every user and bump versions on every
consume. `auth_middleware` puts `is_debug` into `AuthState` (read per request, so a grant
takes effect without re-login), and `require_debug` answers `404` for everyone else so
the endpoints aren't advertised. Still limited to shops and baskets the user is a
member of, like `/items/*`. Consumptions show every member's. Item names come only from
`basket_items` rows in the user's baskets, never the global `items` row, so graph nodes
from other people's baskets show without a name.
`GET /auth/me` exposes the flag to the client. Code: `domain/debug.rs`, `api/debug.rs`,
`infrastructure/postgres/debug.rs`;
tests: `tests/debug_views.rs`.

## Testing

`task test` runs everything below against a disposable Postgres. Plain `cargo test` falls
back to the dev database on :5433. Tests assert outcomes a user or client would notice,
not internal call sequences.
- **Unit (`#[cfg(test)]`):** solver properties, language-tag validation, password/TOTP/
  recovery-code helpers, and backward compatibility of the stored JSON in
  `sync_changes`/`processed_commands`.
- **Auth (`tests/auth_flows.rs`):** sign-up only completing with a confirmed authenticator,
  no login without a second factor, codes working once, session idle/revocation, password
  and authenticator changes, verified-email sharing, guest upgrade/merge/cleanup, and OIDC
  users and the daily check against a fake provider. `tests/passkeys.rs` drives the real
  WebAuthn verification with a software authenticator (`webauthn-authenticator-rs`). `tests/oidc_adapter.rs` runs the real
  OIDC adapter against an in-process issuer (signatures, audience, key rotation, refused vs.
  unreachable). `common::register` signs up through the real flow; TOTP codes come from
  `common::totp_code`.
- **Domain integration (`tests/*.rs`):** command pipeline, sharing, ordering, search and
  debug views, driven through the real handlers and Postgres.
- **HTTP (`tests/http_api.rs`):** the real router in-process (`webserver::router`, via
  `tower::ServiceExt::oneshot`). Covers auth (including the email change and
  account deletion routes), rate limiting, debug gating, sharing authorization, the legal
  links and protobuf push/pull.
- **WebSocket (`tests/sync_events.rs`):** the router on a local port with real sockets.
  Covers auth, which users get `changed`/`profile_changed`, and that ending a session
  closes its socket.
- **Concurrency (`tests/concurrency.rs`):** racing members get exactly one accept, and
  incremental pullers never miss a change. Both fail without the global lock.
- **Cross-stack:** the offline/online and multi-user merge scenarios run the real client
  against this backend; see "Testing" in `frontend/CLAUDE.md` (`task test:e2e`).

## Docker image

`backend/Dockerfile` builds with the **repository root** as context
(`docker build -f backend/Dockerfile .`, as in `.gitlab-ci.yml`), because `build.rs` compiles
`../contracts/seldon_sync.proto`. The root `.dockerignore` whitelists only what the
build needs.

## Logging

`tracing` with a configurable `format` (`json`/`compact`/`pretty`/`yaml`) and `level` in
`config/*.yaml`. `yaml` (`libs/log_format.rs`) is a custom formatter that pretty-prints
JSON-shaped field values as block scalars instead of one escaped line — used in
`config/dev.yaml` (`level: debug`, needed to see request/response bodies). The level
applies to `tower_http` too, so request lines (paths with search queries) only show up at
`debug`. Auth endpoints
log request/response bodies via `api/middleware/logging.rs`, with passwords, tokens, codes
and secrets redacted; the protobuf sync
endpoints log their decoded structs directly in the handler instead, since raw protobuf
bytes aren't human-readable.


## Observability

Traces, logs and metrics go over OTLP/HTTP to `tracing.otlp_endpoint`; unset (tests,
self-hosters without a stack) exports nothing. Stdout logging stays as configured.
- **Wiring:** `infrastructure/telemetry.rs` builds the providers (resource
  `service.name=seldon-backend`, `deployment.environment.name` from `tracing.environment`,
  sampling by `tracing.trace_sample_ratio`); `main.rs` adds the span layer
  (`tracing-opentelemetry`) and the log bridge to the subscriber, and flushes them on
  SIGINT/SIGTERM. Log records carry the trace id of the span they happen in.
- **Spans** mark units of work, not every method: one per request
  (`api/middleware/telemetry.rs`, named by route template, never the full URL, which would
  carry search terms); use cases (`command::Handler::execute` with command and outcome,
  `pull_changes`, every auth, sharing, item and account operation); leaving the process
  (`db.<repository>.<method>` on the command and auth repositories, OIDC, SMTP); waiting
  (`command_lock`, the global lock); and CPU work (`solve_shop_order` with `graph.weights`
  and `graph.solve`, `password_hash`). No spans on helpers or per loop element. A live
  updates connection is its own trace (`sync_events.connection`: user, messages sent,
  `closed_by`); its heartbeat session checks stay outside it, or an hours-long connection
  would collect thousands of children. Always `#[tracing::instrument(skip_all)]`:
  arguments hold emails, codes and passwords, so fields are added explicitly and only
  what the privacy policy names: user ids, kinds, error codes, counts, durations.
- **Span fields:** the request span gets `enduser.id` (auth middleware), `error.code`
  (every `ApiError`, so 4xx are searchable too) and `sync.commands` on a push. Use-case
  spans carry `user_id` (sign-in flows record it once the user is known, in
  `issue_session`), sharing the entity kind, OIDC the provider, mail its kind, command
  execution its `command_id`. Spans that notify other devices record `notified_users` and
  `notified_devices` (`notification::publish_to`); maintenance records what it deleted.
- **Metrics** (`domain/telemetry.rs`, instruments on the global meter, no-ops without a
  provider), each aimed at a risk:
  - requests: `http.server.request.duration` with route, status and `error.code` (taken
    from the `ErrorCode` response extension `ApiError` sets);
  - the global command lock: `seldon.command.duration`, `seldon.command.lock_wait.duration`;
  - ordering, which runs inside that lock on unbounded history:
    `seldon.ordering.solve.{duration,items,consumptions}`;
  - sync: `seldon.sync.pull.{duration,changes}`, `seldon.sync.push.commands`, live updates
    `seldon.sync.events.{connections,closed,missed}`;
  - database (`infrastructure/postgres/metrics.rs`, gauges): `seldon.db.pool.connections`
    by state, `seldon.db.table.{rows,bytes}` from `pg_stat_user_tables` every 5 minutes;
  - jobs and external services: `seldon.maintenance.{runs,deleted}`, `seldon.mail.sent`,
    `seldon.oidc.duration` by provider, operation and outcome, `seldon.auth.hash.duration`.

  Exported every 15 s (Grafana's `$__rate_interval` assumes
  that; the SDK's 60 s default leaves the dashboards empty). Attributes stay low-cardinality: route templates, command
  names, outcomes, never ids. In Prometheus they appear as e.g.
  `seldon_ordering_solve_duration_seconds_bucket{job="seldon-backend"}`.
- **Local stack** (`task deps:up`, `backend/observability/`, the same components as
  citadel's): Alloy receives OTLP on `localhost:4320` and forwards traces to Tempo, logs to
  Loki's OTLP endpoint (trace ids as structured metadata) and metrics to Prometheus by remote
  write. Grafana on http://localhost:3001 with the "Seldon backend" and "Seldon ordering"
  dashboards (`observability/grafana/dashboards/`), traces linked to their logs and back.
  No alert rules yet; process resources (memory, CPU) are left to the hosting stack.
  Retention 14 days. Production uses a separate shared stack; only the endpoint changes.

## Known gaps

- No uniqueness on basket or shop names: a user can end up with two baskets with the
  same name, e.g. by being added to someone else's.
