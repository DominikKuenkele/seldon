# Seldon

Personal/family offline-first shopping list app whose actual goal is to auto-order each
shop's list in the sequence items are usually bought there, learned from consumption
history. Monorepo: `backend/` (Rust/Axum/Postgres) and `frontend/` (Flutter).

## Running it

- `task deps:up` — every dev container (`backend/compose.yaml`): Postgres, Mailpit
  (http://localhost:8025), Authentik (http://localhost:9000) and the observability stack
  (Grafana on http://localhost:3001). `task deps:down` stops them, `task deps:reset` wipes
  all their data and starts them fresh.
- `task be:up` — backend on :3000
- `task fe:up` (Android) / `task fe:web:up` (web dev server on :8080) — the backend address
  comes from `API_URL` in the git-ignored root `.env`, e.g. the machine's LAN IP for a
  phone; mobile builds require it
- `task check` (alias `task pc`) — everything before a commit: `lint`, `test` (all
  suites), then `security`; stops at the first failure.
- `task lint` — `cargo fmt --check`, clippy (pedantic, configured under `[lints]` in
  `backend/Cargo.toml`), `cargo deny check` (`backend/deny.toml`; needs
  `cargo install cargo-deny`), `dart format` and the analyzer
  (`frontend/analysis_options.yaml`). Keep it clean; it's not in CI yet.
- `task security` (here: `go-task security`) — dependency advisories (`cargo deny`,
  `osv-scanner`; accepted ones in `backend/deny.toml` and `backend/osv-scanner.toml`),
  secrets in git history and pending changes (`gitleaks`, `.gitleaks.toml`), no Google
  Play Services in the Android build, nothing loaded from Google by the web build.
  `/review-security` runs it first, then reviews by hand and reports in the chat.

## Architecture at a glance

- **Backend is a command-sourcing sync server**, not REST CRUD: the client pushes typed
  commands (protobuf, `contracts/seldon_sync.proto`), the server validates and applies
  them, and appends a full snapshot to an append-only change log that clients pull
  incrementally by cursor. See `backend/CLAUDE.md`.
- **Frontend is offline-first**: SQLite is the source of truth on-device, mutations go
  through a local outbox and sync in the background. See `frontend/CLAUDE.md`.
- **Items** (the product catalog — "Milk", "Apples", ...) are one global table shared
  across all users and baskets, deduplicated by normalized name server-side. Detailed in
  `backend/CLAUDE.md`.

## In-flight work

Login rework is built: guests, direct accounts with mandatory TOTP, email-first sign-up,
password reset, passkeys/FIDO2 keys, Authentik via OIDC, device sessions; see "Accounts
and sessions" in `backend/CLAUDE.md`.

The ordering feature (shop lists auto-sorted by learned purchase sequence) is built — see
"Ordering feature" in `backend/CLAUDE.md`.

## Working conventions

- Discuss non-trivial design/architecture questions before implementing — a question is
  not authorization to go build it.
- Never start/stop/restart the dev servers (backend or Flutter) — the user runs those
  themselves, always. To verify a backend change against the dev DB, run a throwaway
  instance on a spare port instead of touching the running one:
  `sed 's/port: 3000/port: 3099/' backend/config/dev.yaml > /tmp/dev-test.yaml`.
- Comments only when really necessary, and then only a short "why" the code can't show (a
  non-obvious invariant, workaround or ordering hazard). Prefer expressive names; no doc
  comments that restate the signature, no narration of the change. Design rationale
  belongs in the `CLAUDE.md` files. Check the diff for added comments before finishing.
- Backend migrations run automatically on startup (`sqlx::migrate!` in
  `backend/src/infrastructure/postgres/mod.rs`) — adding a file under `backend/migrations/` is enough,
  no manual migrate step.
