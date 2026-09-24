---
description: Review the current diff for correctness bugs before committing/pushing
---

First, run the deterministic linters and capture their output — don't ask the
correctness review to reproduce what these already catch reliably: `cargo clippy
--all-targets` from `backend/` if any backend files changed, `flutter analyze` from
`frontend/` if any frontend files changed. Skip whichever side has no changes.

Then run the `code-review` skill on the current diff at medium effort. This is meant to
be run before committing or pushing — fast, focused on real correctness bugs rather
than style.

Report both together: a short "Lint" section (clippy/analyze warnings that touch files
in this diff — call out new ones distinctly from pre-existing ones if any show up) followed
by the correctness-review findings. Don't let pre-existing, unrelated warnings dominate
the report — the diff's own changes are the point.

Pay particular attention to invariants specific to this codebase:

- Optimistic concurrency: `expected_version`/`expected_basket_version` checks in
  `backend/src/domain/command/mod.rs` must reject on mismatch without partially mutating
  state.
- Item identity and membership scoping: anything touching `items`, `basket_items`,
  membership, or `backend/src/domain/item.rs` must not leak usage/history to someone who
  isn't a member (see `backend/CLAUDE.md`, "Item identity" and "Sharing").
- Offline-first correctness on the Flutter side: `frontend/lib/services/
  local_command_repository.dart` and `sync_service.dart` — optimistic local mutations
  must stay consistent with what the corresponding command will do server-side, and
  rejection handling must not leave the local replica diverged from the server.
- Anything touching the sync protocol (`contracts/shopping_sync.proto`,
  `backend/src/domain/command/mod.rs`, the Dart sync services) for backward compatibility
  and version-conflict handling.
