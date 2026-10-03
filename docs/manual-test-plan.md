# Manual test plan

Grouped by feature. Each case lists the combination to try and what must be true for it
to pass. Mark the Pass column (✓, or the platforms that passed) once a case passes; note
failures with the case ID.

## Setup

- `task deps:up`, `task be:up`, then the app via `task fe:up` (Android) and
  `task fe:web:up` (web, http://localhost:8080).
- Mail arrives in Mailpit (http://localhost:8025), traces and metrics in Grafana
  (http://localhost:3001), the OIDC provider is Authentik (http://localhost:9000).
- A debug user needs `UPDATE users SET is_debug = true WHERE …` by hand.

**Dimensions** to combine where a case says so:

| Dimension   | Values                                                                   |
| ----------- | ------------------------------------------------------------------------ |
| Platform    | **A** Android phone, **W** web (desktop browser), **WM** web on a phone  |
| Orientation | portrait, landscape                                                      |
| User        | guest, direct account (password + authenticator), direct account (passkey only), OIDC (Authentik) |
| Network     | online, offline (flight mode / DevTools offline), backend stopped        |
| Language    | German, English                                                          |
| Devices     | one, two devices on the same account, two users sharing                  |

---

## 1. First start and onboarding

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 1.1 | Fresh install (A) / fresh browser profile (W), online | No sign-in screen; a guest is created silently; the tutorial starts after the first load. |  |  |
| 1.2 | Tutorial: tap through every step | Each coach mark points at the right control (header, basket pill, shop pill, add button); the pen-doodle circle/arrow sits on its target; the FAB isn't drawn above the marks; texts read naturally in DE and EN. |  |  |
| 1.3 | Tutorial: skip on the first step | Tutorial closes at once; the privacy notice follows once. |  |  |
| 1.4 | Privacy notice: accept, restart the app | Notice doesn't come back; tutorial doesn't come back. |  |  |
| 1.5 | Existing user (already has baskets) on a new device | No tutorial. |  |  |
| 1.6 | Settings → Tutorial | Tutorial replays; afterwards the privacy notice doesn't show again. |  |  |
| 1.7 | Fresh install, offline | App opens without crashing; the guest is created once the network is back; nothing typed in the meantime is lost. |  |  |
| 1.8 | Tutorial in landscape and after rotating mid-tutorial | Marks reposition on their targets; nothing overflows. |  |  |
| 1.9 | Splash and launcher icon (A), favicon and tab title (W) | Splash colour matches the dark logo; the round and square launcher icons have enough margin; the favicon is recognisable. |  |  |

## 2. Baskets and shops

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 2.1 | No basket yet: open the basket pill, create one | Sheet opens, name is trimmed, the new basket becomes selected; empty state shows the add hint. |  |  |
| 2.2 | Create a shop the same way | Shop is selected; the item list sorts for it. |  |  |
| 2.3 | Create with an empty or whitespace-only name | Nothing is created; the ✓ is disabled or nothing happens. |  |  |
| 2.4 | Name with 200 characters; with 201 | 200 works; 201 cannot be entered or is rejected with a translated message. |  |  |
| 2.5 | Very long basket and shop names | Pills fade the text instead of overflowing; the FAB doesn't cover the text; the sheet lists show full or ellipsised names. |  |  |
| 2.6 | Switch between several baskets and shops | List and order change immediately; the selection survives an app restart. |  |  |
| 2.7 | Delete a basket / shop by swiping in the sheet (the selected one and another one) | Confirmation appears; after deleting the selected one another entry (or the empty state) is selected; no stale name in the pill. |  |  |
| 2.8 | Sheets in landscape | Sheets scroll, “create” input isn't cropped, the keyboard doesn't hide the input. |  |  |
| 2.9 | Tap outside the create input | Creating is cancelled; nothing half-created remains. |  |  |

## 3. Items in the list

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 3.1 | Tap the add button, type a name, press ✓ / Enter | Pill morphs into the input; item is added at the right place for the selected shop; keyboard stays open for the next item. |  |  |
| 3.2 | Leading/trailing spaces, different case (“ milk ”, “Milk”) | Stored trimmed; the display keeps your spelling; no duplicate in the list. |  |  |
| 3.3 | Add an item that is already in the list | No duplicate row. |  |  |
| 3.4 | Autocomplete: type 2+ letters of an item used before (online) | Suggestions from your own baskets only (never another user's items); no gap between input and the suggestion list; tapping one adds it. |  |  |
| 3.5 | Swipe a suggestion away | It's removed from your history, not from other users'; it doesn't come back on the next search. |  |  |
| 3.6 | Autocomplete offline | No crash, no error toast spam; adding by typing still works. |  |  |
| 3.7 | Mark bought: swipe right-to-left, and tap the item | Check animation, then the item slides out; counts as a purchase in the selected shop. |  |  |
| 3.8 | Mark bought with no shop selected | Toast “select a shop first”; the item stays. |  |  |
| 3.9 | Delete: swipe left-to-right, and the delete button | Item disappears and doesn't come back after a sync; no error in the logs. |  |  |
| 3.10 | Delete an item, then add it again | It reappears; its purchase history (order position) is kept. |  |  |
| 3.11 | Quickly mark several items bought in a row | Every one is processed; none jump back. |  |  |
| 3.12 | Collapse the input (tap outside, back gesture) | Input morphs back into the add button; typed text isn't added by accident. |  |  |

## 4. Ordering (the core feature)

Use one shop and record purchases by marking items bought in a deliberate order.

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 4.1 | Buy A, B, C, D in this order on 2–3 trips | The basket shows A, B, C, D in that order for that shop. |  |  |
| 4.2 | One trip in a different order (D before A) | The order stays with the majority; the debug graph shows the opposing trip in red (see 13.4). |  |  |
| 4.3 | Change your habit consistently over several trips | The order follows; older trips weigh less (half-life). |  |  |
| 4.4 | Trip split: buy some items, wait > 45 min, buy the rest | The two sessions count as separate trips (debug consumptions show this). |  |  |
| 4.5 | Item never bought at this shop | Sorted to the end, keeping its own order. |  |  |
| 4.6 | Item added offline (no catalog id yet) | At the end until the next sync, then sorted into place. |  |  |
| 4.7 | Same shop, two different baskets | Purchases from both feed one order for the shop. |  |  |
| 4.8 | Two members of a shared shop buy items | Both people's purchases shape the order; both see the same order. |  |  |
| 4.9 | Switch shop with the same basket | Order changes to that shop's learned order. |  |  |
| 4.10 | Device clock wrong (set to the future) | Purchases still count; the server time is used. |  |  |

## 5. Sync and offline

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 5.1 | Offline: add, buy and delete items, create a basket and a shop; go online | Everything appears on the server and the second device; no duplicates, no toast spam. |  |  |
| 5.2 | Backend stopped while editing, then started | Changes stay local, sync on reconnect (timer or foreground) without a restart. |  |  |
| 5.3 | Kill the app right after an edit while offline, reopen online | The edit is kept and synced. |  |  |
| 5.4 | Two devices, same account, both online | An edit on one appears on the other within seconds (live updates). |  |  |
| 5.5 | Two devices, same item, both offline: one deletes it, the other buys it; both go online | Both converge to the same state; nothing crashes; no endless retries. |  |  |
| 5.6 | Pull up past the end of the list | A sync runs (indicator), list updates. |  |  |
| 5.7 | App in the background for > 5 min, then foreground | Sync runs on resume; live updates reconnect. |  |  |
| 5.8 | Web: two tabs | Both stay consistent; no errors in the browser console. |  |  |
| 5.9 | Debug sheet during 5.1 | Outbox count goes up offline and back to 0 after sync; cursor advances. |  |  |

## 6. Sharing

Needs two direct accounts with verified email (U1, U2) and one guest.

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 6.1 | U1 shares a basket with U2's email | U2 sees the basket with its items within seconds; the sheet shows “shared”. |  |  |
| 6.2 | Share with an unknown or unverified email | Translated error; nothing reveals whether the address has an account. |  |  |
| 6.3 | Share as a guest | Not possible / prompts to create an account. |  |  |
| 6.4 | U1 and U2 edit the shared basket at the same time | Both converge; no lost items. |  |  |
| 6.5 | U1 removes U2 | The basket disappears for U2; U1 keeps it. |  |  |
| 6.6 | U2 leaves | Gone for U2, still there for U1. |  |  |
| 6.7 | The last member leaves | Gone for everyone. |  |  |
| 6.8 | U1 deletes a shared basket | Deleted for everyone. |  |  |
| 6.9 | Share a basket but not its shop (and vice versa) | U2 sees the basket but not the shop; sorting for U2 uses U2's own shops. |  |  |
| 6.10 | Share a shop | Both see the same learned order (4.8). |  |  |
| 6.11 | Two baskets with the same name after sharing | Both show; nothing breaks (known gap: not unique). |  |  |

## 7. Sign-up and sign-in

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 7.1 | Guest with data → sign up with email, code, password + authenticator | The account keeps the guest's lists; recovery codes are shown once. |  |  |
| 7.2 | Guest → sign up with a passkey (A and W) | Works; no password asked. |  |  |
| 7.3 | Sign up with an email that already has an account | Same screens as a new email; Mailpit gets an “account exists” mail instead of a code. |  |  |
| 7.4 | Abandon sign-up after the code, sign up again later | The email isn't blocked. |  |  |
| 7.5 | Sign in: password + TOTP; password + recovery code; passkey | Each works; a recovery code works once only. |  |  |
| 7.6 | Wrong password; wrong TOTP 5 times | Translated errors; after 5 wrong codes the step ends and you start over. |  |  |
| 7.7 | Sign in as a guest with data into an existing account | Guest data is merged into the account. |  |  |
| 7.8 | Sign out, sign in as a different user | Local data of the first user is gone; only the new user's lists show. |  |  |
| 7.9 | OIDC (Authentik): first login as a guest | Guest upgrades in place, keeps the data; Authentik shows the configured name. |  |  |
| 7.10 | OIDC provider with `listed: false` | Only visible after “More sign-in options”; not on sign-up. |  |  |
| 7.11 | “Can't sign in?”: email code + second factor, set a new password | Works; without a second factor it can't be completed. |  |  |
| 7.12 | “Can't sign in?” with no email entered (A and W) | The same validation message on both platforms. |  |  |
| 7.13 | Session revoked from another device while the app is open | The same person is asked to sign in again; unsynced changes and lists are kept. A guest starts over. |  |  |
| 7.14 | Sign-in screen in landscape and with the keyboard open | Nothing overflows; nothing is hidden behind the camera cut-out; no invisible header. |  |  |
| 7.15 | Codes: paste, long-press select | Pasting a full code works; codes can be selected. |  |  |
| 7.16 | Rate limit: many failed attempts quickly | A translated “too many attempts” message, no crash. |  |  |

## 8. Account page

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 8.1 | Open the account page (A portrait/landscape, W) | It's a page with a back button; the title isn't under the camera, “Sign out” isn't behind the navigation bar. |  |  |
| 8.2 | Change password (with proof) | Works; other sessions end; this one stays. |  |  |
| 8.3 | Set up / replace the authenticator | QR and code work; the old one stops working. |  |  |
| 8.4 | Add a passkey; remove it | Both work (A and W). |  |  |
| 8.5 | Try to remove the last way in (only passkey; or the authenticator when there's no passkey) | The action isn't offered or is refused with a clear message; no exception. |  |  |
| 8.6 | Remove the password when a passkey exists | Allowed. |  |  |
| 8.7 | Change email | Code goes to the new address; the old one keeps working until confirmed; other sessions end. |  |  |
| 8.8 | Show / regenerate recovery codes | New codes are shown once; old ones stop working. |  |  |
| 8.9 | Device sessions: sign out another device | That device is asked to sign in again (7.13). |  |  |
| 8.10 | Delete the account | Proof required; afterwards a fresh guest; shared baskets stay for the other members. |  |  |
| 8.11 | Cancel every dialog halfway (back gesture, tap outside) | No exception, no half-applied change. |  |  |
| 8.12 | OIDC user opens the account page | Only what applies to OIDC users is offered. |  |  |

## 9. Header and settings panel

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 9.1 | Swipe down on the header | The settings panel opens; the title isn't under the camera. |  |  |
| 9.2 | Swipe up on the panel, tap outside, back gesture | Each closes it. |  |  |
| 9.3 | Tap each tile | Ripple is visible; account, language, server (A only), tutorial and about open correctly. |  |  |
| 9.4 | Panel in landscape | Two columns, no scrolling, nothing cut off, still closes by swiping up. |  |  |
| 9.5 | Header actions (order and icons) | As agreed; no reload button. |  |  |
| 9.6 | Little height (landscape with keyboard) | The header is dropped; the list stays usable. |  |  |

## 10. Server choice (Android only)

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 10.1 | Switch to an unreachable URL | Refused with a message; nothing is wiped. |  |  |
| 10.2 | Switch to another reachable server | Confirmation warns about signing out and wiping; afterwards a fresh guest there; the old operator's legal links are gone. |  |  |
| 10.3 | Switch back to the default | Works the same way. |  |  |
| 10.4 | Server dialog on the pink background | Inputs are readable (no grey-on-pink). |  |  |

## 11. Legal pages and emails

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 11.1 | Impressum and privacy policy from About (A and W) | Rendered in the app from the server; match the operator config; mention the telemetry. |  |  |
| 11.2 | Same offline after having opened them once | Cached version shows. |  |  |
| 11.3 | Every email type in Mailpit (sign-up code, account exists, reset, email change, sharing if any) | Plain text, account/request language, code in the subject, greeting and sign-off, footer with why the mail came and the operator; no HTML, no images, line breaks correct. |  |  |

## 12. Language

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 12.1 | Device German / English, no account language | App follows the device; an unsupported device language falls back to English. |  |  |
| 12.2 | Choose a language in settings while signed in | App switches immediately; another device on the same account follows; emails use it. |  |  |
| 12.3 | Walk every screen in both languages | No English strings in German (apart from the debug UI), no cut-off long German words, errors translated. |  |  |

## 13. Debug mode (debug user)

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 13.1 | Toggle positions | Items show their ordering position; turning it off hides them. |  |  |
| 13.2 | Debug sheet | Sync state, consumptions and the graph summary load; “items · edges · conflicts” match the server. |  |  |
| 13.3 | Open graph → Arcs and Matrix | Both render; pinch and pan work; labels sit on their rows and columns; the matrix fits the width at first. |  |  |
| 13.4 | Graph after 4.2 (deliberate opposite trip) | Red cells/arcs appear for the opposing weight; the red weights add up to the server's conflicts number; a pair the order puts against the majority is outlined. |  |  |
| 13.5 | Threshold slider, “Conflicts only” | Weak pairs disappear; “shown” count updates. |  |  |
| 13.6 | Tap an item | Details list before/after/conflicts with both weights; tapping it again clears. |  |  |
| 13.7 | Non-debug user | No toggle, no debug sheet; `/debug/*` answers 404. |  |  |

## 14. Layout, rotation and platform

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 14.1 | Rotate on every screen and sheet | No overflow stripes; nothing behind the camera or the navigation bar; landscape uses the space beside the camera. |  |  |
| 14.2 | Keyboard open on every input | The input stays visible; nothing jumps. |  |  |
| 14.3 | Android back gesture on every sheet, dialog and page | Closes the topmost thing only; never leaves the app unexpectedly. |  |  |
| 14.4 | Web: browser back/forward, reload on each page | No blank page; reload keeps the session and data. |  |  |
| 14.5 | Web: DevTools network tab, full session | No request to any Google domain (fonts, CDNs). |  |  |
| 14.6 | Android: `task security` / the APK | No Google Play Services dependency. |  |  |
| 14.7 | Logs during a full session (`fe:up`) | No “EXCEPTION CAUGHT” blocks. |  |  |

## 15. Errors and observability

| ID  | Combination | Acceptance | Pass | Notes |
| --- | ----------- | ---------- | ---- | ----- |
| 15.1 | Force a server error (e.g. stop Postgres briefly) | The app shows a generic translated error, recovers afterwards; the response has an `X-Trace-Id`. |  |  |
| 15.2 | Grafana after a session | Dashboards show requests, command lock, solve time, sync lag, live updates, mail; the trace of 15.1 is found by its id. |  |  |
| 15.3 | Inspect a few traces and logs | Only user ids, kinds, codes, counts and durations; no names, emails, item names or tokens. |  |  |
