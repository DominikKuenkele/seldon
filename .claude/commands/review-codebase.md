---
description: Full-codebase review across backend and frontend
---

First, run the deterministic linters across the whole project and capture their
output in full — don't ask the correctness review to reproduce what these already
catch reliably: `cargo clippy --all-targets` from `backend/`, `flutter analyze` from
`frontend/`.

Then run the `code-review` skill targeting the entire repository (both `backend/` and
`frontend/`, not just the current diff) at high effort. This is meant for periodic,
thorough sweeps rather than every commit — broader coverage than `/review-changes`,
may surface less-certain findings too.

Do not escalate to the `ultra` (multi-agent cloud) tier automatically — that stays a
separate, explicit, user-triggered `/code-review ultra` invocation since it's billed.

Report both together: a "Lint" section with the full clippy/analyze output, then the
correctness-review findings. Don't fix or suppress existing lint warnings as part of
this — this command reports, it doesn't gate or auto-clean.

Pay particular attention to invariants specific to this codebase (see
`backend/CLAUDE.md` and `frontend/CLAUDE.md` for the full architecture):

- Optimistic concurrency and idempotency in the command-sourcing sync model
  (`backend/src/domain/command/mod.rs`): every mutating command must check
  `expected_version`, dedupe via `processed_commands`, and never partially apply state
  on rejection.
- Item identity and membership scoping (`backend/src/domain/item.rs`,
  `basket_items` reactivation lifecycle, sharing in `backend/src/domain/sharing.rs`).
  Every basket/shop access must go through membership, and the global `items` catalog
  must never leak usage to someone without access.
- Offline-first consistency between the Flutter replica (`frontend/lib/services/
  local_command_repository.dart`, `sync_service.dart`) and what the server will
  actually do — optimistic local mutations, rejection/reconciliation handling, and
  cursor-based pull correctness.
- Missing or mismatched database indexes relative to actual query patterns (this has
  been a real, previously-found class of bug in this codebase).
- Any hand-ported logic from deleted prototype code (e.g. `backend/src/domain/
  graph.rs`) staying faithful to its documented behavior while fixing the specific
  gaps that were identified when it was ported.
