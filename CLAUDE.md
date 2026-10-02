# Seldon

Offline-first shopping list for families whose actual goal is to sort each shop's list in
the order items are usually bought there, learned from purchase history. Monorepo:
`backend/` (Rust, Axum, Postgres), `frontend/` (Flutter), `contracts/` (the protobuf sync
protocol both share). Details in `backend/CLAUDE.md` and `frontend/CLAUDE.md`.

## Running it

- `task deps:up` / `deps:down` / `deps:reset`: all dev containers (Postgres, Mailpit on
  :8025, Authentik on :9000, Grafana on :3001).
- `task be:up`: backend on :3000. `task fe:up` (Android) / `task fe:web:up` (web on :8080);
  the backend address comes from `API_URL` in the git-ignored root `.env`.
- `task check` (alias `pc`): lint, all tests, then security. Run it before committing; CI
  only builds the backend image on tags.
- `task lint`: rustfmt, pedantic clippy, cargo-deny, dart format, the Dart analyzer. Keep
  it clean.
- `task security`: dependency advisories, secrets (gitleaks), no Google Play Services in
  the Android build, nothing loaded from Google by the web build. `/review-security` runs
  it and reviews by hand.

## Architecture

- **The backend is a command-sourcing sync server**, not REST CRUD: clients push typed
  commands, the server validates and applies them and appends full snapshots to a
  per-user change log that clients pull by cursor.
- **The frontend is offline-first**: SQLite on the device is the source of truth,
  mutations go through a local outbox and sync in the background.
- **Items** ("Milk") are one global catalog shared by all users, deduplicated by
  normalized name on the server; nothing about that sharing may be visible to a user.
- **The learned order is computed on the server** and reaches clients as part of the shop
  snapshot.

## Product constraints

- Android and web only.
- The Android app must work without Google Play Services (F-Droid).
- Neither app nor web build may load anything from Google (fonts, CDNs, font fallback):
  that would send users' IPs to Google without consent.
- Guest first: everyone starts as a guest without any screen; accounts are optional.
- Meant for public instances with few users each: one backend process, a global command
  lock. Scaling beyond that is a deliberate later step (see `backend/CLAUDE.md`).

## Working conventions

- Discuss non-trivial design or architecture questions before implementing. A question
  is not an instruction to build it.
- Never start, stop or restart the dev servers (backend, Flutter); the user does that. To
  verify a backend change, run a throwaway instance on a spare port:
  `sed 's/port: 3000/port: 3099/' backend/config/dev.yaml > <scratch>/dev-3099.yaml`.
- The user runs the test suites. Quick checks (build, clippy, analyzer, unit tests) are
  fine; the integration and end-to-end suites only when asked.
- Comments only when really necessary, and then only a short "why" the code can't show (a
  non-obvious invariant, workaround or ordering hazard). Prefer expressive names; no doc
  comments that restate the signature, no narration of the change. Design rationale
  belongs in the `CLAUDE.md` files. Check the diff for added comments before finishing.
- Backend migrations run on startup; adding a file under `backend/migrations/` is enough.
