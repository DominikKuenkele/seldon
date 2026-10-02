# Frontend (Flutter)

Offline-first: SQLite (`sqflite`) is the source of truth on-device. The backend is only
ever reached through the sync protocol described in `backend/CLAUDE.md`, plus a couple of
online-only reads (`GET /items/search`, `DELETE /items/{id}`).

## Platforms

Only Android and web are built and published, so only `android/` and `web/` exist. Another
platform can be added back with `flutter create --platforms=ios .` (or `macos`, `windows`,
`linux`); it then needs the app ID `de.dominikkuenkele.seldon`, the name "Seldon" and, for
passkeys, its own bridge.

Android and web run the exact same code. Platform-conditional logic exists in
only three spots: passkeys (below, "Accounts"), the server choice (mobile only, see
"Server"), and `sqflite` (the on-device SQLite package everything above is built on),
which has no web implementation at all, so
`DatabaseService._initDatabase()` (`lib/services/database.dart`) checks `kIsWeb` and
swaps in `sqflite_common_ffi_web`'s WASM/IndexedDB-backed `databaseFactory` instead of
the native one. Every other service (`ReplicaRepository`, `LocalCommandRepository`,
`SyncService`) only ever touches the backend-agnostic `Database`/`Transaction`/`Batch`
API, so they need no awareness of which backend is active. One-time setup before `task
fe:web:up` will work: `task fe:gen-proto` (see below) plus `task fe:web:setup-sqlite`,
which generates `web/sqlite3.wasm` and `web/sqflite_sw.js` — gitignored (large downloaded
binaries, not hand-authored source); only needs re-running, with `--force`, if
`sqflite_common_ffi_web`'s version changes.

## Server

`ServerConfig` (`lib/services/server_config.dart`) decides which backend the app talks to;
every service reads `ServerConfig.url` per request. The default is the build's
`--dart-define=API_URL=…`: every mobile build must set it to its operator's server (the
app refuses to start without one), while web falls back to the page's own origin (the
single-domain deployment). The dev tasks pass `API_URL` from the git-ignored root `.env`. On mobile, Settings → Server lets people use a self-hosted
instance: the address is checked against its `GET /legal`, then switching signs out,
wipes local data (`AuthService.logout`) and forgets the old operator's legal links.

## Android builds

- **No Google Play Services**, so the app can go to F-Droid: passkeys use
  `androidx.credentials` alone (see "Accounts"), and `./gradlew app:dependencies` must not
  list `com.google.android.gms`. Check that whenever a plugin is added.
- **Release signing** comes from `android/key.properties` (git-ignored; `storeFile`,
  `storePassword`, `keyAlias`, `keyPassword`); without it, release builds use the debug
  key.
- The app ID `de.dominikkuenkele.seldon` can never change once
  released: store listings and passkey bindings hang off it. It's also the OIDC redirect
  scheme (`de.dominikkuenkele.seldon://auth`, manifest and `oidc_login.dart`), which no
  other app can claim, and Authentik's redirect URI.
- **Icons** (launcher icons, adaptive and monochrome layers, web favicon and manifest
  icons) are rendered from `assets/branding/seldon-icon-<theme>.svg` (the favicon from the
  bolder `seldon-favicon-<theme>.svg`, legible at tab size) by `task fe:gen-icons`
  (`scripts/generate_icons.sh`; `-- light` for the light theme; needs `rsvg-convert` and
  ImageMagick). The output is checked in so builds don't need those tools; don't edit the
  PNGs by hand.

## Web deployment

Build with `task fe:web:build` (`--no-web-resources-cdn`), so CanvasKit is served from our
own origin instead of `www.gstatic.com`. `web/flutter_bootstrap.js` points
`fontFallbackBaseUrl` at our origin too, where nothing is hosted: Flutter would otherwise
fetch fonts for missing glyphs (emoji, other scripts) from `fonts.gstatic.com`. Such glyphs
render as boxes instead. Either request would send visitors' IPs to Google without consent.

## Material

The UI imports `package:material_ui/material_ui.dart` (Flutter's standalone Material
package), never `package:flutter/material.dart`. The two are separate copies, and mixing
them fails with errors like "`TextTheme` can't be assigned to `TextTheme?`".
Localizations come from `GlobalMaterialLocalizations.delegates` of `material_ui`, not
`flutter_localizations`.

The Prata font is bundled (`assets/fonts`, set as the theme's `fontFamily`, its OFL license
registered in `main`) instead of using `google_fonts`, which fetched it from Google at
runtime: that leaked users' IPs and showed a fallback font on an offline first start.

The logo symbol in the app is `SeldonMark` (`lib/widgets/seldon_mark.dart`), a painter
copying `assets/branding/seldon-icon-light.svg`: sharp at any size, single-colour on
request, and no SVG package. Keep the two in sync when the logo changes.

## Generated protobuf bindings

Unlike the backend (`build.rs` regenerates its Rust bindings from
`contracts/seldon_sync.proto` on every `cargo build`, so they're never stale and never
checked in), Dart has no equivalent automatic build-time codegen step. `lib/generated/`
is checked into git, so builds (CI, F-Droid) don't need `protoc`, and only ever refreshed
by hand via `task fe:gen-proto` (wraps `scripts/generate_contracts.sh`) — run it whenever
`seldon_sync.proto` changes. One-time setup: `protoc` installed, plus
`dart pub global activate protoc_plugin`. The l10n classes
(`lib/l10n/app_localizations*.dart`) are git-ignored too; Flutter regenerates them on
`pub get`, `run`, `build` and `test`.

## Write path

`LocalCommandRepository` (`lib/services/local_command_repository.dart`) is the only place
that builds commands. Every mutating call, in one SQLite transaction: applies the
optimistic change to the local replica tables, and enqueues the serialized
`CommandEnvelope` protobuf bytes into `outbox_commands` (state machine: `pending →
in_flight → acknowledged`/`rejected`). Rows left `in_flight`, whether by a failed push or
by the app dying mid-push, go back to `pending`: on failure, and at startup in
`SyncService.initialize`. Resending is safe because the server deduplicates by
`command_id`. Push and pull requests time out after 30s, so a hung connection can't block
syncing. Basket/shop `version` columns double as "client's
best-known server version" — every command reads-then-bumps it locally to mirror the
increment the server will apply if accepted.

## Screen state

`ShoppingLists` (`lib/services/shopping_lists.dart`, a `ChangeNotifier` owned by
`ShoppingListScreen`) is the single source of baskets, shops, the selection and the
selected basket's items, reread from the replica after every mutation and sync. The
selection is derived (the chosen id if it still exists, otherwise the first entry), as is
loading (no items yet for the current basket and shop), so nothing can point at a deleted
entry. The screen keeps only UI state, like card animations.

Sheets and dialogs are separate routes: their `builder` runs once, so anything they show
from the screen must come through a `ListenableBuilder` on its source, never a captured
value.

Landscape only has to stay usable: sheets and dialogs scroll
(`AlertDialog(scrollable: true)`), and below 260 px of height (landscape with the
keyboard open) the screen drops its header and tightens the bottom bar. The settings
panel never scrolls, since swiping up closes it; in landscape its entries go into two
columns to fit.

`ShoppingListScreen` composes the list; its pieces live in `lib/widgets/`: the settings
panel with language picker and about (`settings_panel.dart`), the server switch
(`server_dialog.dart`), search suggestions (`search_suggestions.dart`), the shared
`PillInput` behind the add-item and create fields, `VerticalSwipeDetector` for the
header and settings swipes, and `showToast` for every toast except the account sheet's,
which draws its own since a `SnackBar` would land behind the sheet.

## Tutorial

`CoachMarks` (`lib/widgets/coach_marks.dart`, drawing in `pen_doodle.dart`) walks through
the basket button, shop button, + and header without dimming the app: each step draws an
oval around its target and an arrow from a short text in a felt-tip-like stroke, animated
as if drawn, in one of the logo's colours (`AppStyles.brand*`); the list area stays blank
meanwhile. A step whose target isn't laid out is skipped, and `avoid` keeps the ovals
around the two pills off the + button that overlaps them.

`Onboarding` (`lib/widgets/onboarding.dart`) owns the first-start hints so the screen only
places its keys: the tutorial targets, the steps, and the order tutorial → privacy card.
The tutorial starts by itself only on a fresh start (`Onboarding.tutorialSeen`, a
per-device `OnceFlag`, is unset and the first load finds no baskets); otherwise the flag
is set silently, so an existing user never sees it. Settings → Tutorial replays it.

## Sync loop

`SyncService` (`lib/services/sync_service.dart`) runs after every local mutation, when
connectivity returns, when the app comes back to the foreground (`AppLifecycleListener`
in `shopping_list_screen.dart`, forced past any backoff), when the server pokes via
`SyncEventsService` (below), when the list is pulled up past its bottom
(`PullUpToRefresh`, also forced; the list is bottom-anchored, so `RefreshIndicator`
doesn't fit), and on a periodic tick. The tick is every 30s, stretched to
every 5 min while live updates are connected, since the server then announces changes
itself:

1. **Push**: batch-send all `pending` outbox commands; mark each `acknowledged`/
   `rejected` per the server's per-command result.
2. **Reconcile on rejection**: wipes the local `baskets`/`basket_items`/`shops` replica
   entirely and re-pulls from cursor 0. There's no per-entity refetch endpoint, and the
   change log always carries full snapshots, so a full rebuild is the simplest correct
   recovery from any local/server drift.
3. **Pull**: incremental, cursor-based (`sync_state.server_cursor`), applies snapshots
   transactionally.
4. **Rebase-and-retry**: a `version_conflict` on one queued command also chain-fails
   every command queued after it for the same basket/shop, since each one's
   `expected_version` was built off the previous command's assumed (never actually
   applied) local bump — not because those later commands are themselves in conflict.
   `SyncService._rebaseVersionConflicts` rebuilds those specific outbox rows (a fresh
   `expected_version` off the just-reconciled replica, a new `command_id` — required,
   since `processed_commands` dedupes by `command_id` and would otherwise just replay
   the old rejection forever) and requeues them as `pending`. Only `rejection_code ==
   "version_conflict"` is retried this way; every other rejection is a genuine,
   non-transient problem a rebase can't fix. Capped by the outbox's `retry_count`
   column. If the rebuilt command's target already reflects the desired end state (e.g.
   the item was already removed by another device), the row is marked `acknowledged`
   instead of resubmitted; if the basket/shop itself is gone, it's left `rejected`.
   Successful rebasing sets a "sync again" flag so the next queued sync pass (see
   below) picks the re-armed commands up.
5. A second mutation racing an in-flight `sync()` call doesn't just no-op: `sync()`
   coalesces it into one more automatic pass right after the current one finishes, so
   a change made mid-sync isn't left stranded in the outbox until the next periodic
   tick.

## Live updates

`SyncEventsService` (`lib/services/sync_events_service.dart`) holds a WebSocket to the
backend's `/sync/events` while the logged-in screen is visible. It is started in
`initState` and `onShow`, and stopped in `onHide` and `dispose`; the OS suspends
backgrounded apps anyway. On `ready` it syncs and reloads the profile (`refreshProfile`).
On `changed` it syncs, and on `profile_changed` it reloads the profile. `SyncService.sync()`'s
coalescing absorbs the echo of this device's own changes.

- **Reconnects:** a watchdog reconnects after 120s without any message (heartbeats come every
  50s), with backoff from 1s to 60s. It reconnects immediately when connectivity returns.
- **Status:** `isConnected` feeds `SyncService.liveUpdatesConnected` and the debug sheet.

## Accounts

`AuthService` (`lib/services/auth_service.dart`) talks to the backend's `/auth/*` (see
"Accounts and sessions" in `backend/CLAUDE.md`) and keeps the session token in the
`KeyValueStore`; every request sends it as `Authorization: Bearer`.

- **Everyone starts as a guest:** without a session, `AuthService.ensureSession` (at start
  and on every sync) creates one, and the app opens the shopping screen. `AuthScreen` is
  only reached from the settings ("Create account or sign in") or after a rejected session.
  Its steps: credentials → second factor (login); or email + optional password → emailed
  code → "passkey or authenticator app" (the app only with a password) → recovery codes
  (sign-up); or "Can't sign in?" → emailed code + authenticator/recovery code + optional
  new password. Signing in also offers each OIDC provider and "Sign in with a passkey"
  (not sign-up, which only creates direct accounts), and a passkey or security key
  instead of the code.
- **Passkeys** go through `PasskeyClient` (`lib/services/passkey_client.dart`), which hands
  the server's WebAuthn options as JSON to the platform: on Android the `seldon/passkeys`
  method channel (`PasskeyChannel.kt`, Credential Manager without Play Services, so
  Android 14+ with a credential provider), on web `window.SeldonPasskeys` from
  `web/passkeys.js` (loaded in `index.html`). Failures come back as `cancelled`,
  `unsupported` or `rejected`; any other platform reports `unsupported`.
- **OIDC:** `signInWithOidc` (`lib/services/oidc_login.dart`) runs the provider's page with
  PKCE via `flutter_web_auth_2`, checks `state`, and hands the code to the backend. Redirects:
  `de.dominikkuenkele.seldon://auth` on Android (`CallbackActivity` in the manifest), `<origin>/auth.html` on
  web (`web/auth.html` posts the result back).
- **Switching accounts:** signing in as a different user wipes local data, except when a
  guest merged into the account: then only the replica and cursor are reset
  (`DatabaseService.resetReplica`) and the outbox is kept, since its commands now belong to
  the account.
- **Rejected session (L7):** for an account, `invalidateSession` only drops the token.
  Lists and unsynced changes stay, syncing pauses (no silent guest), and `AuthScreen` asks
  the same person to sign in again, which then pushes the queued changes. "Discard and
  continue as guest" wipes them. A rejected guest just starts over as a new guest.
- **Legal links:** `LegalService` fetches the operator's imprint and privacy URLs by
  language from `GET /legal` at start and caches them, so they're listed offline too.
  `pickLegalUrl` takes the displayed language, then English, then any. The backend's own
  pages (paths) open inside the app (`openLegalPage` → `LegalPage`), fetched as Markdown,
  cached for offline reading and rendered in the app's styles by `MarkdownView` (the
  `markdown` parser plus our own widget mapping); an operator's own URLs open in the
  browser. `LegalLinks` shows
  them in Settings → About and on the auth screen's first step. About also opens Flutter's
  license page, which lists every package from the build's `NOTICES` plus the Prata font.
- **Settings:** guests only see "Create account or sign in". Accounts get `AccountSheet`:
  signed-in devices (sign out others); for direct accounts email (change: new address →
  proof → emailed code), password, authenticator app and passkeys (set, change, remove),
  each confirmed with a passkey if there is one, otherwise password + code; deleting the
  account (a warning, plus a proof for direct accounts), which then starts over as a new
  guest; and logout.
- **Privacy notice:** guests are created without any screen, so `Onboarding` shows a
  one-time `PrivacyNoticeCard` linking the privacy policy once its URL is known
  (`LegalService.privacyNoticeSeen`, a `OnceFlag`) and the tutorial is done. It floats below the header over the list's usually
  empty top, since a `MaterialBanner` would push the whole screen down.

## Sharing

Baskets and shops can be shared (see "Sharing" in `backend/CLAUDE.md`). Membership is managed
online-only through `ApiService.listMembers`/`addMember`/`removeMember`, from the share icon in
`SelectionSheet`, which opens `ShareSheet` (`lib/widgets/share_sheet.dart`).
- The member list itself is only fetched online. Locally there's just each snapshot's
  `member_count`, stored in `baskets`/`shops.member_count`.
- `member_count` drives the share icon: `person_outline` when it's only you,
  `group_outlined` when shared. Snapshots from before the count existed carry 0, which
  is stored as 1.
- Entities shared with you arrive through normal pulls; leaving, or being removed,
  arrives as a delete.
- Your own user id for the "(you)" label comes from `/auth/me`, cached by `AuthService`.
- People you already share something with (`ApiService.contacts`) appear as chips
  under the member list, filtered as you type; one tap shares with them.
- Guests can't share; the server answers `login_required`.

## Localization

Flutter gen-l10n. The strings are in `lib/l10n/app_<lang>.arb`, with `app_en.arb` as the
template, and the generated `AppLocalizations` sits next to them. Access them via
`context.l10n` (`lib/l10n/l10n.dart`).

- **Adding a language:** add one ARB file, including its own `languageName` ("Deutsch").
  The language picker lists every supported locale automatically, and
  `test/l10n_test.dart` fails if a language misses a key. Debug-only UI stays English.
- **Which language is shown:** the account's language (`/auth/me` → `language`, cached by
  `AuthService` for offline starts) if set. Otherwise the device language when supported.
  Otherwise English (`resolveSupportedLocale`).
- **Changing it:** the Settings sheet saves it to the account (`LocaleService.setLanguage`,
  online-only), so it applies on every device. Other open devices switch immediately via
  the live-updates `profile_changed` message.
- **Every request** sends `Accept-Language` (`languageHeader()`).
- **Errors:** services never build user-facing text. They throw codes (`AuthError`,
  `SharingError`) or pass the server's `rejection_code`, and the UI translates those
  through the `LocalizedErrors` extension.

## Item ordering

`ApiService.getBasket(id, {shopId})` re-sorts the basket's items client-side to match
the selected shop's learned purchase order when one is given —
`ReplicaRepository.applyShopOrder` (`lib/services/replica_repository.dart`) merges the
basket's items with `shopItemOrder(shopId)` (the shop's `ordered_canonical_item_ids`,
already synced locally into `shops.ordered_item_ids` alongside every other change; no
extra sync surface). Items whose `canonicalItemId` isn't in the shop's order — never
bought there, or an offline-added item not yet resolved against the server's catalog —
are appended at the end in their original relative order rather than interleaved, and a
shop with no order yet (never had a consumption) leaves the list unchanged. Switching
the selected shop (`_switchShop` in `shopping_list_screen.dart`) reloads the basket so
the new shop's order is applied immediately.

## Item search/autocomplete

Explicitly online-only (`ApiService.searchItems`/`deleteItem`) — no local item cache, no
offline dedupe logic. This is intentional, not a gap: identity correctness doesn't depend
on it (see backend's item-identity model), it's purely a UX nudge toward reusing existing
spellings.

## Debug mode

`DebugService` (`lib/services/debug_service.dart`) asks `GET /auth/me` for `is_debug` on
every `ShoppingListScreen` start (cached in secure storage for offline starts, cleared on
logout). Debug users get a small bug button top-left of the top bar that toggles debug
mode (persisted). While on, item cards show `pos N · <canonical id>` from the locally
synced shop order, and a second button opens `DebugSheet` (`lib/widgets/debug_sheet.dart`):
local sync cursor/outbox counts, plus the online-only `/debug/*` graph and consumption
views. Purely UI gating — the server enforces access on its own.

## Testing

- **`flutter test`** runs the unit tests: l10n, shop ordering, the local command
  repository's version chaining and optimistic state, and the cap on rebasing a command
  that keeps conflicting (against a canned `MockClient` server). They use in-memory
  SQLite (`test/support/fakes.dart`). `ShoppingLists` is tested against a fake
  `ApiService` whose reads can be held open, to finish loads out of order.
- **`task test:e2e`** (root Taskfile, `scripts/test_e2e.sh`) starts a disposable Postgres
  and the real backend on spare ports and runs `test/integration`. Without `BACKEND_URL`
  those tests are skipped.
  - Each `Device` in `test/integration/harness.dart` is one app installation: its own
    in-memory database, outbox and `SyncService` (`SyncService.withDependencies`), and a
    controllable online flag.
  - Users sign up through the real flow: TOTP codes from `test/support/totp.dart`, the
    email code from a throwaway Mailpit the script starts (`MAIL_URL`). Further devices
    sign in with the user's recovery codes, since a TOTP code works only once.
  - The scenarios cover offline edits on several devices and users, conflicts and
    rebasing, deletes and member removal racing offline edits, leaving and re-sharing,
    the shared shop order, app restarts mid-push, an unreliable network, guests
    signing up or merging into an existing account with queued offline edits, deleting an
    account (shared baskets stay with the others, the device starts over as a guest), and
    changing the email (other devices sign back in with the new address).
  - Each device's HTTP goes through a `FaultyClient` (`test/support/faulty_client.dart`),
    so a scenario can make the next push or pull fail: unreachable, response lost after
    the server applied it, a server error, a garbled body, a 401, or held open while the
    device keeps editing.
  - They were checked to fail when rebasing, startup recovery, per-shopper trips,
    command deduplication, reverting a failed push or the follow-up sync are broken.
- **Dependencies are injected** only for testability: `DatabaseService.using`,
  `KeyValueStore` (`SecureKeyValueStore` in the app), `OnlineStatus`, and `SyncService`'s
  `http.Client`. The app keeps using the default singletons.

## Known gaps

- An item added while offline has an empty local `canonical_item_id` until the next
  successful sync resolves it against the server's catalog — see "Item ordering" above
  for how that interacts with sorting.
