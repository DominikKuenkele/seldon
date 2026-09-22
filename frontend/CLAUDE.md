# Frontend (Flutter)

Offline-first: SQLite (`sqflite`) is the source of truth on-device. The backend is only
ever reached through the sync protocol described in `backend/CLAUDE.md`, plus a couple of
online-only reads (`GET /items/search`, `DELETE /items/{id}`).

## Write path

`LocalCommandRepository` (`lib/services/local_command_repository.dart`) is the only place
that builds commands. Every mutating call, in one SQLite transaction: applies the
optimistic change to the local replica tables, and enqueues the serialized
`CommandEnvelope` protobuf bytes into `outbox_commands` (state machine: `pending →
in_flight → acknowledged`/`rejected`). Basket/shop `version` columns double as "client's
best-known server version" — every command reads-then-bumps it locally to mirror the
increment the server will apply if accepted.

## Sync loop

`SyncService` (`lib/services/sync_service.dart`) runs after every local mutation, when
connectivity returns, and every 30s:

1. **Push**: batch-send all `pending` outbox commands; mark each `acknowledged`/
   `rejected` per the server's per-command result.
2. **Reconcile on rejection**: wipes the local `baskets`/`basket_items`/`shops` replica
   entirely and re-pulls from cursor 0. There's no per-entity refetch endpoint, and the
   change log always carries full snapshots, so a full rebuild is the simplest correct
   recovery from any local/server drift.
3. **Pull**: incremental, cursor-based (`sync_state.server_cursor`), applies snapshots
   transactionally.

## Item search/autocomplete

Explicitly online-only (`ApiService.searchItems`/`deleteItem`) — no local item cache, no
offline dedupe logic. This is intentional, not a gap: identity correctness doesn't depend
on it (see backend's item-identity model), it's purely a UX nudge toward reusing existing
spellings.

## Known gaps

- Basket items render in `added_at` order; nothing yet applies a shop's learned
  `ordered_canonical_item_ids` to sort the list (backend doesn't populate it yet either —
  see the ordering feature in `backend/CLAUDE.md`).
- An item added while offline has an empty local `canonical_item_id` until the next
  successful sync resolves it against the server's catalog.
