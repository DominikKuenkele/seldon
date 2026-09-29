---
description: Security review of the backend and frontend (whole codebase, or just the current changes)
argument-hint: "[changes]"
---

Security review of this project. Report in the chat only: don't write any files, don't
fix anything or change config, and don't install tools without asking.

**Scope:** `$ARGUMENTS`
- Empty → the whole codebase: `backend/`, `frontend/`, `contracts/`, and the committed config
  and deployment files.
- `changes` → only the current diff (`git diff HEAD` plus untracked files). Still read the
  surrounding code as needed to judge whether a change opens a hole.

Read `CLAUDE.md`, `backend/CLAUDE.md` and `frontend/CLAUDE.md` first. The architecture
(command-sourcing sync, global item catalog, api → domain → infrastructure layering) decides
where checks must live.

## 1. Deterministic checks

Run `task security` (in this shell `go-task security`) and include the relevant raw
output. It covers Rust and Dart advisories (`cargo deny`, `osv-scanner`), licenses, secrets in
the working tree and git history (`gitleaks`), no Google Play Services in the Android build,
and no Google requests from the web build. If a tool is missing, say so and continue.

Judge each hit: a known-vulnerable function we never call, or a dev-only key, is noise to
explain, not a finding. Never print secret values, only file and line.

## 2. Threat checklist

Go through each area, citing `file:line` for every claim.

**Sign-in and sessions** (`backend/src/domain/auth/`, `infrastructure/postgres/auth.rs`,
`infrastructure/oidc.rs`, `api/auth.rs`, `api/middleware/{auth,rate_limit}.rs`)
- Tokens and codes: CSPRNG, only hashes stored, idle expiry, logout and revocation really
  ending sessions and closing their WebSockets.
- Every flow's second factor and attempt limits: sign-up, password login, passkey login,
  password reset, email change. Can any step be skipped, replayed (TOTP step, recovery code,
  passkey ceremony, pending ids) or reached with another user's id?
- Enumeration: do responses or timing reveal whether an email has an account (sign-up,
  reset, email change)?
- Proofs for sensitive changes (`Proof`, `/auth/me/*`): password, authenticator, passkeys,
  email, account deletion. Can a stolen session alone take over the account for good?
- The sign-in rule (`WaysIn::can_sign_in`, `remove_credential`): races that lock an account out.
- OIDC: ID token checks (issuer, audience, signature, key rotation), the code exchange, the
  daily refresh check, refresh tokens encrypted at rest. Could an OIDC login attach to a
  direct account by email?
- Passkeys: `rp_id`/origins, ceremonies taken exactly once, signature counter, the Android
  bridge (`PasskeyChannel.kt`) and `web/passkeys.js` passing options and results unchanged.
- Guests: merging into an account (`account::Handler::merge_guest`), cleanup, and deletion
  (`delete_user`): can someone merge or delete data that isn't theirs?
- Rate limiting: which endpoints it covers, and the `X-Forwarded-For` trust.

**Authorization and tenant isolation.** This matters most here. Baskets and shops are
shared via membership (`basket_members`/`shop_members`, every member has full rights); the
`items` catalog is global.
- Every query touching `baskets`, `shops`, `basket_items` or `consumption_history` must be
  scoped by the requesting user's membership; `sync_changes` and `processed_commands` by
  recipient/user. Check each `infrastructure/postgres/**` query, each command in
  `domain/command/mod.rs`, `domain/sharing.rs` and `domain/account.rs`. Can a non-member
  name an id in a command or sharing call and read, change or influence it (e.g. a shop's
  order)? Does a removed member or a deleted account really lose access, and do change-log
  fan-outs only reach current members?
- Global catalog: nothing may reveal that *another* user has used an item (names, ids,
  existence or timing through search, snapshots, debug views or the upsert).
- Sharing contacts (`GET /sharing/contacts`) and member lists: only people you already share
  with.
- `/debug/*`: gated by `users.is_debug` (`require_debug`) **and** still membership-scoped.
- `/sync/events` WebSocket: auth-first-message flow, timeout, session expiry on an open
  socket, and whether any payload could leak another user's activity.

**Input handling and DoS**
- SQL: all parameters bound; LIKE patterns escaped (`infrastructure/postgres/item.rs`).
- Unbounded input: commands per push, name lengths, request body size, pull `limit`,
  WebSocket connections per user or IP, protobuf decoding limits, emails sent per address.
- Expensive work a client can trigger repeatedly: argon2 hashing, `graph::solve` on every
  consume for large shops, OIDC requests to the provider.

**Transport, CORS, headers, deployment**
- CORS (`application.web_origins`) relative to the auth mechanism (bearer token, no cookies).
- Server URL (`frontend/lib/services/server_config.dart`): http vs https, WS vs WSS, what a
  malicious server a user switches to could get from the app.
- Committed config (`backend/config/*.yaml`), the Dockerfile and `.dockerignore`.

**Logging and data exposure**
- `api/middleware/logging.rs` redaction and the debug-level struct logging in sync
  handlers: are tokens, codes, passwords or other users' data ever written to logs?
- Error responses leaking internals (DB errors, stack details).
- Emails: what they reveal, to whom.

**Frontend** (`frontend/lib/`, `frontend/web/`, `frontend/android/`)
- Session storage: Keystore/Keychain on native, localStorage via
  `flutter_secure_storage_web` on web (its encryption key sits in the same localStorage).
  Is anything else sensitive stored?
- Client-side-only checks the server doesn't also enforce. The debug toggle is UI-only by
  design; verify that the server enforces access on its own.
- Local data after logout, account deletion or a server switch (`AuthService`, `LegalService`).
- OIDC redirect handling (`oidc_login.dart`, `web/auth.html`, the Android callback scheme):
  `state` check, and whether another app or page could catch the code.
- External links (`url_launcher`): only operator-configured URLs.

## 3. Report

For each finding give:
- a severity (Critical / High / Medium / Low)
- `file:line`
- a concrete attack scenario: who the attacker is (another logged-in user, an anonymous
  client, someone with device access, a malicious server), what they do, and what they gain
- a suggested fix, which layer it belongs in, and a confidence level

Rank findings most severe first. Mark "needs verification" findings explicitly rather than
overstating them. End with a short summary table and the Known/deferred list.
