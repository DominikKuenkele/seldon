---
description: Security review of the backend and frontend (whole codebase, or just the current changes)
argument-hint: "[changes]"
---

Security review of this project. Report only: don't fix anything, don't change config,
and don't install tools without asking.

**Scope:** `$ARGUMENTS`
- Empty → the whole codebase: `backend/`, `frontend/`, `contracts/`, and the committed config
  and deployment files.
- `changes` → only the current diff (`git diff HEAD` plus untracked files). Still read the
  surrounding code as needed to judge whether a change opens a hole.

Read `CLAUDE.md`, `backend/CLAUDE.md` and `frontend/CLAUDE.md` first. The architecture
(command-sourcing sync, global item catalog, api → domain → infrastructure layering) decides
where checks must live.

## 1. Deterministic checks first

Run what's available and include the raw output:
- **Rust advisories:** `cargo audit` from `backend/`. If it isn't installed, say so and suggest
  `cargo install cargo-audit`; don't install it yourself.
- **Dart:** `flutter pub outdated` from `frontend/`. Only flag packages with known advisories,
  not merely old ones.
- **Committed secrets:** grep tracked files (`git ls-files`) for credentials. Check the database URLs in
  `backend/config/*.yaml`, API keys and private keys, and never print secret values in the
  report, only the file and line.

## 2. Threat checklist

Go through each area, citing `file:line` for every claim.

**Authentication** (`domain/auth.rs`, `infrastructure/postgres/auth.rs`, `api/auth.rs`, `api/middleware/auth.rs`)
- Session id generation (entropy/CSPRNG), expiry enforcement, logout actually invalidating.
- Password hashing (bcrypt cost), minimum password policy, account enumeration via
  register/login responses or timing differences.
- Brute force: is there any rate limiting on `/auth/*`?

**Authorization and tenant isolation.** This matters most here. Baskets and shops are
shared via membership (`basket_members`/`shop_members`, every member has full rights); the
`items` catalog is global.
- Every query touching `baskets`, `shops`, `basket_items`, `consumption_history` or
  `shop_item_*` must be scoped by the requesting user's membership. `sync_changes` and
  `processed_commands` must be scoped to the recipient/user.
  Check each `infrastructure/postgres/**` query, each command in `domain/command/mod.rs`,
  and `domain/sharing.rs`. Can a non-member name a basket, shop or basket item id in a
  command or sharing call, and read, mutate, or influence (e.g. transitions/order) it?
  Does a removed member really lose access, and do change-log fan-outs only reach current
  members?
- Global catalog: nothing may reveal that *another* user has used an item. Check its
  names, ids, existence or timing, through search, snapshots, debug views or the upsert
  behavior.
- `/debug/*`: gated by `users.is_debug` (`require_debug`) **and** still membership-scoped.
- `/sync/events` WebSocket: auth-first-message flow, timeout, what happens when a
  session expires on an open socket, and whether any payload could leak another user's activity.

**Input handling and DoS**
- SQL: all parameters bound. LIKE patterns escaped (`infrastructure/postgres/item.rs`).
- Unbounded input: commands per push, name lengths, request body size, pull `limit`,
  WebSocket connections per user or IP, and the protobuf decoding limits.
- Expensive work a client can trigger repeatedly (e.g. `graph::solve` on every consume for
  large shops).

**Transport, CORS, headers**
- CORS policy in `webserver.rs` relative to the auth mechanism (header token, no cookies).
- HTTP vs HTTPS (`frontend/lib/constants/app_constants.dart`), and WS vs WSS derived from it.

**Logging and data exposure**
- `api/middleware/logging.rs` redaction and the debug-level struct logging in sync handlers:
  are session ids, passwords or other users' data ever written to logs?
- Error responses leaking internals (DB errors, stack details).

**Frontend** (`frontend/lib/`)
- Session storage: Keychain/Keystore on native, localStorage via `flutter_secure_storage_web` on
  web (its encryption key sits in the same localStorage). Is anything else sensitive stored?
- Client-side-only checks that the server doesn't also enforce. The debug toggle is UI-only by
  design; verify that the server enforces access independently.
- Outbox/replica on shared devices after logout (`AuthService` clearing behavior).

## 3. Report

For each finding give:
- a severity (Critical / High / Medium / Low)
- `file:line`
- a concrete attack scenario: who the attacker is (another logged-in user, an anonymous
  client, someone with device access), what they do, and what they gain
- a suggested fix, which layer it belongs in, and a confidence level

Rank findings most severe first. Mark "needs verification" findings explicitly rather than
overstating them. End with a short summary table and the Known/deferred list.
