# Backend (Rust / Axum / Postgres)

Mutations are typed commands (`POST /sync`), reads an incremental pull of the user's
change log (`POST /sync/changes`), both protobuf (`contracts/seldon_sync.proto`, compiled
by `build.rs` on every build). Plain JSON exists only for auth, item search, sharing,
legal pages and debug views.

## Layers

Strict `api → domain → infrastructure`, shared data types in `entities/`. Every feature
follows this split.

- **`api/`** translates wire formats into domain calls and back: handlers, DTOs with a
  `From<entity>` per response, middleware. No SQL, no business rules. Handlers return
  `ApiResult<…>` and use `?`; each domain error has one `From<…> for ApiError`.
  Malformed input is rejected here; those rejections are deterministic, so they're never
  stored as processed commands.
- **`domain/`** holds the business logic and the traits it needs (repositories, mailer,
  OIDC provider, change notifier), injected as `Arc<dyn …>`. No `sqlx`, serde or
  protobuf. A command's transaction is a `CommandUnitOfWork` that hands out small
  per-concern repositories; add new persistence to the fitting one rather than growing
  one big interface.
- **`infrastructure/`** implements those traits: all SQL, SMTP, OIDC, telemetry. JSON
  stored in the database (change log snapshots, processed command outcomes) goes through
  private serde structs whose field names must stay stable, since old rows are read back.
- **`entities/`** holds plain data types shared by all layers. Only a domain function's
  own input parameters and algorithm internals stay in `domain/`.
- **`libs/`** holds general helpers without business meaning (hashing, tokens, argon2,
  TOTP, clock, text normalization, log format). The domain keeps the rules on top and
  doesn't import crypto crates itself.
- Postgres ENUM types for every closed set of values, never TEXT with a CHECK.

## Sync model

- Every mutating command carries the version it expects; a mismatch is rejected as
  `version_conflict`, never merged.
- `processed_commands (user_id, command_id)` makes commands idempotent: a retry replays
  the stored outcome.
- Each pulled change carries `created_at_ms`, the server time it was logged, so the app
  can tell how recent a removal by someone else is.
- **One global lock** (`pg_advisory_xact_lock`) serializes every command and sharing
  transaction. A command appends to the log of every member of what it touches, and the
  cursor is assigned at insert, not at commit: without the lock, two transactions could
  commit out of cursor order and a client could skip an entry for good, and two members
  could both pass the same version check. Pulls and other reads don't take it (sharing
  reads use a read-only unit of work). Commands queue in-process before taking a
  connection, so waiting for the lock never drains the pool. This is plenty for few users
  per instance; if `seldon.command.lock_wait.duration` grows, per-entity locking is the
  upgrade path.
- Every accepted mutation bumps the entity's version and appends a full snapshot to the
  log of each current member, with that member's own cursor (a sequence, not a time).
  Clients always get full snapshots, never diffs. A snapshot comes from
  `current_state()`, which yields a delete for a deleted entity, so no path can log a
  deleted entity back to life.
- **The tables are the truth, the log only the way there.** A pull's last page lists
  the user's live entities (id, version, member count), read from the tables in the
  same `REPEATABLE READ` snapshot as the page. Clients compare their replica with it,
  and on any difference reload it from `GET /sync/state`, built from the tables. So a
  wrong log can't keep a client diverged.
- A shop may have a location (two nullable columns, both set or both null). It is a plain
  shop attribute like the name: set by `SetShopLocation`, shared with every member, kept
  by purchases. The server only stores it; matching a position against it (a fixed radius)
  happens in the app, so a user's position never reaches the server.
- `MoveBasketItem` deactivates the source entry, so its purchase history stays with the
  source basket, and merges into the target's entry for the same item (the moved amount
  wins unless empty) or adds one under the client's new id. Both baskets are bumped;
  the source's change lists the entry in `moved_out_item_ids`, so clients don't show it
  as removed.
- Basket, shop and basket item ids are client-generated UUIDs, so they can be created
  offline. An id that exists anywhere is rejected as `id_conflict`, checked under the lock.
- Limits keep anonymous guests from bloating the shared catalog: names 1–200 characters,
  500 commands per push, 1 MiB per request, 16 KiB per WebSocket message.

## Errors and language

- The backend never builds user-facing text except emails. Errors are stable codes
  (`{"error": "<code>"}`, `rejection_code` on commands) that the app translates;
  `rejection_message` is English debug text only.
- `ApiError` logs every failure once, at the border: 5xx at `error` with the cause (the
  body only says `internal_error` plus a reference), 429 at `warn`, other 4xx at `info`.
  Every response carries `X-Trace-Id`, so a user's reference leads to the trace.
- Emails use the account's language, else the request's `Accept-Language`, else English.
  They're plain text, one template per mail and language on a shared layout
  (`infrastructure/mail/templates/`): greeting, text, sign-off, and a footer saying why
  the mail came and who runs the instance. No HTML, no images, nothing loaded remotely.

## Accounts and sessions

- **Three kinds of user, each with exactly one way in, never linked:** guests (`anonymous`),
  direct accounts and OIDC logins (keyed by issuer and subject).
- **A verified email belongs to one account**, compared case-insensitively. A sign-up or
  email change to a taken address gets the "account exists" email (checked again when the
  account is created), a first OIDC login with one is refused (`email_taken`), and a
  provider reporting a taken address later keeps it unverified. Duplicates from before stay
  separate accounts; a partial unique index would refuse them, so the checks are in code.
- **A direct account must always be able to sign in** (`WaysIn::can_sign_in`): at least
  one passkey, or a password plus the authenticator app. A removal that would break this
  answers `last_way_in`, checked in the same transaction under the user row's lock.
  Recovery codes always exist.
- **A password never suffices alone:** login always needs a second factor (TOTP, recovery
  code or passkey). Codes and TOTP time steps work once; five wrong codes end a step.
- **Nothing reveals whether an account exists:** sign-up, reset and email change always
  answer `202`; an address that already has an account gets an "account exists" email
  instead of a code. Unknown emails still spend a password hash.
- Sign-up creates the account only at its last step, so an abandoned sign-up never
  blocks an email. "Can't sign in?" needs the emailed code **and** a second factor, so a
  taken-over mailbox alone can't take over the account. Losing every second factor needs
  an admin.
- Security changes (password, authenticator, passkeys, email, deletion) need a proof in
  the request (password plus code, or a passkey) and end every other session.
- Sessions: a random bearer token, only its SHA-256 stored, 90-day idle timeout extended
  on use.
- Guests upgrade in place by signing up or by a first OIDC login; signing into an
  existing account merges the guest's data into it.
- Passkeys are bound to `rp_id`, which can never change for a deployment; Android needs
  the real domain and `assetlinks.json`.
- OIDC: the app is a public client with PKCE, the backend verifies the ID token and issues
  its own session. A daily refresh ends the sessions of users the provider refused,
  or whose login can't be checked because there is no usable refresh token.
  Refresh tokens are stored encrypted. Providers are pure configuration (any OIDC
  provider, name included); `listed: false` hides one behind "More sign-in options",
  for a provider only a few people (e.g. the operator's family) have accounts at. That's
  display only: without an account there, nobody signs in through it.
- Hourly maintenance deletes idle sessions, expired steps and guests without sessions.
- Rate limiting per client IP on the unauthenticated auth endpoints; `X-Forwarded-For`
  only counts from a private peer.

## App versions

`api/middleware/client.rs` reads `X-Seldon-Client` on every request: span fields, the
`seldon.http.client.requests` counter, and the session's `client_platform`/`app_version`
(kept when a request lacks it, e.g. live updates). `domain::client::UpdatePolicy` answers
with `X-Seldon-Update: recommended|required` and `X-Seldon-Update-Url`, the page the app
opens for it (`clients.update_url`, `{version}` filled in; by default that version's GitLab
release); `required` is refused with `426` on the
lists (sync, items, sharing, debug), never on `/auth` and the legal pages, so an outdated
app can still sign out and delete its account. Requests without the header come from apps
that predate it and are never refused. `build.rs` reads `frontend/pubspec.yaml`, so the Docker context includes it.
The "Seldon app versions" dashboard (`app_versions.json`) shows who a minimum would cut off.

## Legal pages

Every deployment has its own Impressum and privacy policy, rendered at runtime from
`legal.operator` in the config plus facts from the code (retention, providers,
telemetry). Startup fails while the operator still has `CHANGE_ME`. Update the templates
(`api/legal/templates/`) whenever stored data, retention or processors change; the traces
and logs may only contain what the privacy policy names.

## Live updates

`GET /sync/events` is a WebSocket that only says "something changed"; **pulling stays the
only data path**, so a lost message loses nothing.
- Auth comes as the first message (browsers can't set headers on the handshake). The
  server subscribes before answering `ready`, and clients pull on `ready`, so nothing
  committed in between is missed.
- Notifications go out after commit, only for accepted commands.
- The notifier is in-process: a second backend instance would need a shared channel
  (e.g. Postgres `LISTEN/NOTIFY`). Reverse proxies must forward upgrades and allow idle
  reads over 50 s.

## Sharing

- Baskets and shops have members with equal, full rights; no owner, no roles.
  Membership is the only access rule, checked by every query.
- Members are added by **verified** email only, never your own (`own_email`); every account
  with your address is left out of your contacts.
- Every change goes to each current member's log. Adding a member sends everyone the
  current state; removing one sends them a delete. Deleting deletes for everyone;
  removing yourself is leaving; the last one leaving soft-deletes it.
- Sharing a basket doesn't share a shop, or vice versa.

## Items

- `items` is global: the server upserts on the canonical name (trim, lowercase, collapsed
  whitespace) and never reveals that another user already had it. Display names keep the
  user's own spelling, from their `basket_items`.
- Search and item deletion are scoped to baskets the user is a member of, never the
  global catalog. Deleting removes the user's history of it, never the `items` row.
- Search matches in the domain, not in SQL: the repository returns the user's 2,000 most
  recently used items with their purchase count, and `rank` filters them on `search_key`
  (case, whitespace and diacritics folded, `ß` to `ss`; Unicode decomposition plus a few
  letters it doesn't split). Names starting with the query come first, then a later word
  starting with it, then a match inside a word; within a tier more purchases, then more
  recent use, then the shorter name. That avoids Postgres extensions (`unaccent`,
  `pg_trgm`) and keeps one folding; a stored search column with a trigram index is the
  upgrade path if users ever have far more items. No typo tolerance yet: it would crowd
  the five suggestions the app shows.
- `GET /items/stats?basket_id=` gives the app what it recommends from: per item of one
  basket's whole purchase history (only its members may ask; purchases by former members
  still count, as for the learned order), the distinct purchase days, their median gap as
  the interval, the last purchase and the shops, for items with enough history, capped per
  shop so a basket's main shop can't crowd out a smaller one; plus the thresholds from
  `recommendations` in the config, so they change without an app release. Inconsistent
  thresholds refuse to start, since they'd silently recommend nothing.
  The app caches it and decides what is due. It isn't part of the basket snapshot, which
  every basket command builds inside the global lock and logs to every member.
- `basket_items` are soft-deleted. Re-adding reactivates the old row so its purchase
  history stays on one id; the row adopts the client's new id (the foreign key cascades
  on update), and `added_at` is reset.

## Ordering

Computed on the server: it aggregates every device's purchases, so computing it per device
would need the full history everywhere and could diverge.
- Only the purchase history is stored; the whole shop's order is re-derived from it on
  every purchase, so changing the interpretation never needs a migration. The result
  lives only in the shop's snapshot, which is how clients get it.
- One order per shop, fed by every basket and member. Trips are split per user and basket
  at 45 minutes without a purchase; within a trip every earlier item counts as before every
  later one, not just the previous one, so one detour can't outweigh the rest of a trip.
  An item bought twice in a trip adds equal weight in both directions for the items in
  between, which never changes the order, so repeats are kept.
- The solver starts greedily: repeatedly the item with the least weight left before it,
  so a history without contradictions gets an order without conflicts. Then it moves
  single items to wherever conflicts drop most. Ties go to the item with the earlier
  average relative position in its trips, then by id, so it's deterministic. Swapping
  only neighbours got stuck: items never bought on the same trip have no edge, so
  nothing moved past them. Old trips decay with `ordering.half_life_trips`.
- Purchase times come from the device clock, falling back to server time when missing or
  in the future.
- It runs inside the global lock (on a blocking thread, off the async workers), so the
  pairs it weighs are bounded: the 20,000 most recent purchases of the shop and the first
  300 purchases of a trip. The history itself is never truncated. Watch
  `seldon.ordering.solve.duration`.
- The order holds at most the 1,000 most recently bought items, since every shop snapshot
  carries it to every member on every purchase; the rest sort last.

## Debug views

Users with `users.is_debug` (set by hand in SQL) can read ordering internals through
separate `/debug/*` endpoints, not extra sync fields, since snapshots are stored for every
user. Everyone else gets `404`, and the views stay scoped to the user's baskets and shops.

## Testing

Tests assert outcomes a user or client would notice, not internal calls. `task test` runs
them against a disposable Postgres: unit tests, domain integration through the real
handlers, HTTP through the real router, WebSockets on a real port, concurrency (fails
without the global lock), and real WebAuthn and OIDC verification. Cross-stack scenarios
live in the frontend (`task test:e2e`).

## Observability

Traces, logs and metrics go over OTLP to `tracing.otlp_endpoint`; unset exports nothing.
- Spans mark units of work: requests, use cases, leaving the process (`db.*`, OIDC,
  SMTP), waiting (the command lock) and CPU work (solving, hashing). Always
  `#[tracing::instrument(skip_all)]` with explicit fields, and only what the privacy
  policy allows: user ids, kinds, error codes, counts, durations. A live-update
  connection is its own trace, without its heartbeat checks.
- Metrics each target a risk (lock, solving, pool, table growth, sync lag, live updates,
  mail, OIDC, maintenance), low-cardinality attributes only, exported every 15 s.
  Dashboards in `observability/grafana/dashboards/`; no alert rules yet.
- Logs: auth request bodies are logged at `debug` with secrets redacted.

## Deployment

One host on 443, routed by the reverse proxy alone: `/api/` and `/.well-known/` to the
backend, `/map/` to the map image, `/tiles/` to pmtiles, the rest to the web app (whose
build must not contain those paths; `frontend/Dockerfile` checks). One prefix per
service, none nested, so no router can shadow another's routes. `backend/proxy/routes.yaml`
does the same in development. The backend also serves its routes at the root for
released apps, which call `:5050` without `/api`, until they are gone.

`backend/Dockerfile` builds with the repository root as context, since `build.rs` needs
`contracts/`. Production config starts from `config/prod.yaml`; `SELDON__SECTION__KEY`
environment variables override it, so secrets can stay out of the file.

The image's `HEALTHCHECK` runs `seldon healthcheck`, since the runtime image has no curl or
wget. It calls `GET /health`, which answers as long as the process serves requests and
touches no dependency, so a database outage doesn't mark the backend unhealthy.

## Known gaps

- Basket and shop names aren't unique, e.g. after being added to someone else's.
- Restoring an older database dump is unsafe: the change log cursors go back with it, so
  clients that already saw higher cursors would skip the new entries. The live entity
  check makes them reload once their replica differs, but whatever they had synced after
  the dump is gone. A log epoch would make the resync immediate.
