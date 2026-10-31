# Seldon

Offline-first shopping list for families whose actual goal is to sort each shop's list in
the order items are usually bought there, learned from purchase history. Monorepo:
`backend/` (Rust, Axum, Postgres), `frontend/` (Flutter), `contracts/` (the protobuf sync
protocol both share). Details in `backend/CLAUDE.md` and `frontend/CLAUDE.md`.

## Running it

- `task deps:up` / `deps:down` / `deps:reset`: all dev containers (the reverse proxy on
  :8000, the map, Postgres, Mailpit on :8025, Authentik on :9000, Grafana on :3001).
  `task map:setup` downloads the map's tiles once. The proxy's routes
  (`backend/proxy/routes.yaml`) must match the server repo's routers.
- `task be:up`: backend on :3000. `task fe:up` (Android) / `task fe:web:up` (web, opened
  on http://localhost:8000); the server address comes from `API_URL` in the git-ignored
  root `.env`: the proxy, as the phone reaches it.
- `task check` (alias `pc`): lint, all tests, then security. Run it before committing; CI
  runs it on merge requests and before every delivery (see below).
- `task lint`: rustfmt, pedantic clippy, cargo-deny, dart format, the Dart analyzer. Keep
  it clean.
- `task security`: dependency advisories, secrets (gitleaks), no Google Play Services in
  the Android build, nothing loaded from Google by the web build. `/review-security` runs
  it and reviews by hand.

## Releasing

- Backend, web and map (`map/`) are delivered on every
  merge to `master`: its pipeline runs `task check`, builds the three images as
  `<date>-<pipeline>` and `:latest`, publishes the Grafana dashboards and records
  a GitLab release `deploy-<version>` with the merged MRs. To roll back, revert on `master`.
- A merge request's `build_test_app` (manual) builds an installable test app against the
  test slot, kept as the MR's "Test app" artifact for a week.
- A merge request's `deploy_test` (manual) builds its images and runs them on
  `test.dominik-kuenkele.de`, a slot shared with other projects (`test-slot.yml` in the `ci-templates`
  repo; the server repo holds the slot's compose file and config). Changes to env vars, config or
  services must be deployed there first.
- The Android app releases deliberately, through a release MR: `task release:app -- X.Y.Z`
  (or an issue labelled `agent-release`) bumps `version: X.Y.Z+<code>` in
  `frontend/pubspec.yaml` (code + 1). The release notes are the entries of
  `frontend/assets/whats_new.json` (the app's "What's new") still without a `release`: the
  task assigns them to this version and generates the store changelogs
  `fastlane/metadata/android/{en-US,de-DE}/changelogs/<code>.txt` from them
  (`tool/release_notes.dart`, at most 500 characters), plus their copies for the APKs'
  versionCodes, `<code × 10 + 1, 2, 4, 9>.txt`: both stores look release notes up by
  versionCode. Merging it makes that `master`
  pipeline build one APK per ABI for F-Droid and the AAB for Play, upload them, and only
  then create the GitLab release `app-X.Y.Z` with its tag (`publish_apk`), so a failed
  build leaves no release behind. Tags start no pipeline. Never tag by hand.
- So the server must always accept older apps: protocol changes ship in a
  backward-compatible backend release first, then the app.
- The app version is `frontend/pubspec.yaml`'s, because F-Droid reads it from source.
  `lib/constants/app_version.dart` repeats it for the app (a test keeps them equal).
- Apps send `X-Seldon-Client: android/X.Y.Z+code`; the `seldon.sessions.active` gauge shows
  which versions are still in use. Apps older than the backend's built-in version (the
  pubspec on `master`) get a quiet update hint; `clients.recommended_app_version`
  overrides it, e.g. to wait for the stores, which deliver days after a release.
  `clients.min_app_version` refuses older apps (`426 app_outdated`, they keep working
  offline): only set it far behind the latest release.
- F-Droid builds the app itself and only publishes it if it matches our signed APK byte
  for byte, so both stores ship our one signing key (uploaded to Play App Signing) and
  users can switch stores. CI builds the APK at F-Droid's build path with the same
  Flutter version (`FLUTTER_VERSION` in `.gitlab-ci.yml`, image from
  `ci/flutter-android/`). Images are built on the runner's own rootless Docker daemon
  (`ci/build-image.sh`), whose build cache persists between jobs. The F-Droid recipe
  lives only in fdroiddata (`metadata/de.dominikkuenkele.seldon.yml`; until the inclusion
  is merged, on the `de.dominikkuenkele.seldon` branch of our fork), and F-Droid adds new
  tags to it on its own.
- Deployment lives in the separate server repo (`seldon/` module); store texts in
  `fastlane/metadata/android/`.

## Architecture

- **The backend is a command-sourcing sync server**, not REST CRUD: clients push typed
  commands, the server validates and applies them and appends full snapshots to a
  per-user change log that clients pull by cursor.
- **The frontend is offline-first**: SQLite on the device is the source of truth,
  mutations go through a local outbox and sync in the background.
- **Items** ("Milk") are one global catalog shared by all users, deduplicated by
  normalized name on the server; nothing about that sharing may be visible to a user.
- **Amounts** ("500g") belong to the basket item, never to the item, so they can't split
  the catalog or the learned order. The user marks them explicitly (`flour #500g`: the
  first `#` up to the next space) instead of us guessing; plurals are left to the
  autocompleter rather than matched.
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
- A change is done when `task check` is green (the merge request's pipeline runs it), new or
  changed behaviour has tests, and UI changes are covered by widget or golden tests.
- Backend migrations run on startup; adding a file under `backend/migrations/` is enough.
- A change users should hear about (a new feature or gesture, not a small fix) adds an
  entry with `"release": null` to `frontend/assets/whats_new.json`, in every language;
  the next app release picks it up.

## Automated agent runs

When you run as the GitLab agent (implementing an issue in CI, not in a session with the user),
these replace the conventions above where they differ:

- The design discussion already happened: the issue was judged clear enough, or its plan was
  approved. Implement it; don't stop to ask.
- You run in the CI check image (Rust, Flutter, `task`), without Postgres. Checks that fit:
  `task be:lint`, `cargo build --tests` and `cargo test --lib` in `backend/`, `task fe:lint`,
  `task fe:test`. Not
  `task be:test`, `task test` or `task check`: they need a database; the merge request's pipeline
  runs them.
- Never start dev servers.
