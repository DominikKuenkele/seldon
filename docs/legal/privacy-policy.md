# Privacy policy

English version of `datenschutzerklaerung.md`; keep both in sync. Fill in everything in
`[square brackets]` and have it checked before publishing.

---

## 1. Controller

[Name]
[Address]
Email: [email]

## 2. What data we process and why

### Using the app without an account (guest)

On first start, the app creates a guest account so your lists can be saved and synced. We
store a random identifier, the device name and when the app was last used. Guest accounts
are deleted automatically once the app hasn't been used for 90 days.

### Account

For an account, we store your email address and the sign-in methods you set up: a
password (only as a hash), the secret of your authenticator app, passkeys or security
keys (only their public keys) and recovery codes (only as hashes). If you sign in through
[OIDC provider], we receive an identifier, your email address and a token we use to check
daily whether that sign-in is still valid there. For each signed-in device, we store the
device name and when it signed in and was last used; you can see and end these sessions
in your account settings.

We send you codes by email to confirm your email address, when you change it and to
restore access; after a change, we inform the previous address. You can change your email
address in your account settings.

### Lists, shops and purchase history

We store your lists, shops and items, and when you ticked off which item in which shop.
From this purchase history, the app works out the order in which items are usually bought
in a shop and sorts the list accordingly. This is the app's core feature.

### Sharing

When you share a list or a shop, all members see its contents and the other members'
email addresses. The order of a shared shop is worked out from all members' purchase
history. Only people with a confirmed email address can be added.

### Security and operation

To limit sign-in attempts, we briefly process your IP address in memory; it isn't stored.
[Our web server / reverse proxy logs requests with IP address, time and requested address
and deletes these logs after [14] days.]

## 3. Legal bases

- Account, lists, sharing, shop order and emails: Art. 6(1)(b) GDPR (providing the app you
  want to use).
- Rate limiting and logs: Art. 6(1)(f) GDPR (our legitimate interest in secure operation).

## 4. Storage on your device

The app only stores what it needs to work on your device: your session token, a device
identifier, an offline copy of your lists, your language and these links. Under § 25(2)
no. 2 TDDDG this needs no consent. We use no cookies, no analytics or tracking tools, and
load no content from third parties, not even fonts.

## 5. Recipients

- [Hosting provider, location], which runs the servers for us (processor).
- [Email delivery service, location], which delivers our emails (processor).
- [OIDC provider], if you sign in through it.

No data is transferred to countries outside the EU.

## 6. Retention

- Sessions: until you sign out, otherwise 90 days after last use.
- Guest accounts: 90 days after last use.
- Accounts with all lists, purchase history and sign-in data: until you delete your
  account in the account settings or ask us to.
  Lists and shops you share with others remain for the other members; your purchase
  history is deleted.
- Codes from emails: after 30 minutes at most.

## 7. Your rights

You have the right of access (Art. 15), rectification (Art. 16), erasure (Art. 17),
restriction of processing (Art. 18), data portability (Art. 20) and to object to
processing based on legitimate interests (Art. 21). Write to [email] for any of these.
You can also change your email address and delete your account yourself in the app's
account settings.

You can also lodge a complaint with a data protection supervisory authority, such as
[competent state authority].

## 8. Obligation to provide data

Without an email address and sign-in details we can't create an account; the app can then
only be used as a guest on one device.

Last updated: [date]
