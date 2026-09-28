# Security review: open findings

Working file from the `/review-security` run on 2026-09-23 (whole codebase). Nothing has
been fixed yet. Tick items off or delete them as they get addressed. No secret values are
recorded here, only locations.

No Critical or High findings. Tenant isolation checked out: no path lets one user read,
change or influence another user's data.

## Medium

- [ ] **M1: Production DB password committed** *(needs verification)*
  - **Where:** `backend/config/prod.yaml:5` is identical to the dev password (8 characters).
    `backend/Dockerfile:7` also copies `config/` into the image pushed by `.gitlab-ci.yml`.
    Git history: commit `edc22ef`.
  - **Verify:** the container starts with `--config-file /etc/shopping/config.yaml`
    (`Dockerfile:20`), so production may mount its own config. Check whether that uses the
    same password.
  - **Fix:** use a distinct production password and rotate it. Read the DB URL from an env
    var or secret, and stop copying `config/` into the image.

- [x] **M2: No rate limiting on `/auth/*`, weak password rule** *Fixed with the login rework (2026-09-25): per-IP limit on the unauthenticated auth endpoints, 10-character minimum, mandatory TOTP, email confirmation.*
  - **Where:** no rate-limit layer in `backend/src/webserver.rs`. `backend/src/api/auth.rs:66`
    only requires 6 characters.
  - **Attack:** anonymous online password guessing, and unlimited account creation with no
    email verification.
  - **Fix:** per-IP and per-account rate limiting in the API layer (e.g. `tower_governor`),
    and a minimum length of at least 8. Fits the planned login rework.

- [x] **M3: bcrypt blocks async worker threads, so anonymous clients can cause a DoS** *Fixed with the login rework: argon2id in `spawn_blocking`, behind the rate limit.*
  - **Where:** `backend/src/domain/auth.rs:79` (register) and `:97` (login) run bcrypt
    cost 12 directly on the tokio runtime; there's no `spawn_blocking`. Register hashes
    *before* the existence check.
  - **Attack:** a few parallel anonymous register requests tie up every worker and stall
    sync, search and WebSocket heartbeats for all users.
  - **Fix:** wrap `hash`/`verify` in `tokio::task::spawn_blocking`. M2 also helps.

- [ ] **M4: Unbounded solver work per consume** *(needs verification)*
  - **Where:** every consume runs `resolve_shop_order` (`backend/src/domain/command/mod.rs`),
    which loads the shop's whole `consumption_history`, sums all pairs within each trip
    (quadratic in trip length) and runs `graph::solve` (20 restarts of adjacent swaps until
    stable). It runs on the runtime inside the transaction, holding the global command lock.
  - **Attack:** a logged-in user adds thousands of distinct items and consumes them at one
    shop; each consume re-reads the history and re-solves the whole shop.
  - **Verify:** benchmark with 1k and 5k items and a long history.
  - **Fix:** cap items per shop and run `spawn_blocking`.

- [ ] **M5: Unbounded input sizes, including the shared item catalog** *(Medium/Low)*
  - **Where:** names are only trimmed, never length-checked (`domain/command/mod.rs:111`,
    `:142`, `:178`). Commands per push are unbounded apart from axum's default 2 MB body
    limit (`api/command_sync.rs:48`), each in its own transaction. New item names land in
    the **global** `items` table (`infrastructure/postgres/command/catalog.rs`).
  - **Attack:** a logged-in user bloats the shared catalog with huge rows, and their own
    change log too.
  - **Fix:** domain validation (e.g. names ≤ 200 characters, rejected as
    `invalid_item_name`), a cap on commands per push in the API layer (the client batches
    200), and an explicit `DefaultBodyLimit`.

## Low

- [x] **L1: Account enumeration.** *Fixed with the login rework: login spends a decoy hash for unknown emails and answers the same, and sign-up answers the same for taken emails, telling only the address's owner by email.* Register answers `409` "User already exists"
  (`api/auth.rs:81`). Login returns early for an unknown email (`domain/auth.rs:96`) but
  runs bcrypt otherwise (`:97`), about 250 ms apart.
  - **Fix:** verify against a dummy hash for unknown emails. Decide the register UX in the
    login rework.
- [x] **L2: Search shows another user's spelling.** *Fixed with sharing (2026-09-24): suggestions now
  use accessible `basket_items` names.* Search returns the global
  `items.display_name` (`infrastructure/postgres/item.rs:31`), and the upsert keeps the
  first creator's spelling (`command/catalog.rs:16`). That reveals someone else created the
  item.
  - **Fix:** return the user's own latest `basket_items.display_name`, as the debug view
    already does.
- [ ] **L1b: Sharing confirms registered emails.** `POST /{baskets|shops}/{id}/members` answers
  `404 user_not_found` for unknown emails (`api/sharing.rs`), so an authenticated member can test
  whether an email has an account. Same class as L1, and only for logged-in users.
- [ ] **L3: The WebSocket ignores logout and expiry.** *Partly fixed with the login rework: the session is re-checked on every heartbeat and on session changes. Connection caps are still missing.* The session is only checked at
  connect (`api/sync_events.rs:103`). There are no per-user or per-IP connection caps, and
  unauthenticated sockets are held for 10s.
  - **Fix:** re-verify on every heartbeat and close when invalid; cap connections.
- [ ] **L4: A duplicate client-chosen id fails the whole push and blocks the queue.**
  Primary-key conflicts in `command/baskets.rs:32`, `command/shops.rs:32` and
  `command/basket_items.rs:20` become a 500 for the entire batch (`api/command_sync.rs:61`),
  and the client retries it forever. This is robustness more than security.
  - **Fix:** map unique violations to an `id_conflict` rejection.
- [ ] **L5: Session ids in logs.** *Partly fixed with the login rework: tokens, codes and secrets are redacted. The `tower_http` level is still hard-coded.* Redaction only masks "password" keys
  (`api/middleware/logging.rs:53`), so the auth `session_id` is logged at debug level in dev.
  `main.rs:31` hard-codes `tower_http=debug`, so production logs every path and query string.
  - **Fix:** redact `session_id`/token keys and make the `tower_http` level configurable.
- [ ] **L6: The app defaults to HTTP.** `frontend/lib/constants/app_constants.dart:5` is
  `http://…`; the HTTPS production URL is only a comment. The WS/WSS choice follows it.
  - **Fix:** a per-build URL via `--dart-define`, with HTTPS for release builds.
- [x] **L7: Session model** *Fixed with the login rework: 90-day sliding sessions, hashed tokens, per-device revocation, and a `401` keeps unsynced changes until the owner signs in again or discards them.* Fixed 24h expiry with no sliding
  renewal. A `401` wipes local data including the unsynced outbox
  (`sync_service.dart:644` → `auth_service.dart:106/138`).
- [ ] **L8: Web session storage.** `flutter_secure_storage_web` keeps the encryption key in
  the same `localStorage` as the value, so any injected script can read the session.
  Informational.
- [ ] **L9: Container hardening.** Unpinned `rust:latest`/`debian:latest` images, running as
  root (`backend/Dockerfile`).

## Not security, noticed along the way

- [ ] `backend/Dockerfile` doesn't copy `build.rs`, `migrations/` or `../contracts`, which
  the build needs, so the image probably doesn't build as is *(needs verification)*.
- [ ] `cargo audit` isn't installed (`cargo install cargo-audit`), so Rust advisories
  weren't checked.
