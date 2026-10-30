# Privacy policy

## 1. Controller

{{ operator.name }}  
{% for line in operator.address %}
{{ line }}  
{% endfor %}
Email: [{{ operator.email }}](mailto:{{ operator.email }})

## 2. What data we process and why

### Using the app without an account (guest)

On first start, the app creates a guest account so your lists can be saved and synced. We
store a random identifier, the device name, the app version and when the app was last
used. Guest accounts are deleted automatically once the app hasn't been used for {{ session_days }} days.

### Account

For an account, we store your email address and the sign-in methods you set up: a
password (only as a hash), the secret of your authenticator app, passkeys or security keys
(only their public keys) and recovery codes (only as hashes).
{% if oidc_providers %}
If you sign in through {{ oidc_providers | join(" or ") }}, we receive an identifier, your
email address and a token we use to check daily whether that sign-in is still valid there.
{% endif %}
For each signed-in device, we store the device name, the app version and when it signed
in and was last used; you can see and end these sessions in your account settings.

We send you codes by email to confirm your email address, when you change it and to
restore access; after a change, we inform the previous address. You can change your email
address in your account settings.

### Lists, shops and purchase history

We store your lists, shops and items, and when you ticked off which item in which shop.
From this purchase history, the app works out the order in which items are usually bought
in a shop and sorts the list accordingly. This is the app's core feature.

A shop can have a location (latitude and longitude, set by you from your current position).
It is stored with the shop and visible to the shop's members only; the app compares it with
your position on your device, which is never sent to us. You can remove it at any time.

### Sharing

When you share a list or a shop, all members see its contents and the other members'
email addresses. The order of a shared shop is worked out from all members' purchase
history. Only people with a confirmed email address can be added.

### Security and operation

To limit sign-in attempts, we briefly process your IP address in memory; it isn't stored.
{% if operator.reverse_proxy_logs %}
Our web server logs requests with IP address, time and requested address and deletes these
logs after {{ operator.log_retention_days }} days.
{% endif %}
{% if telemetry %}

To run the service and find errors, the server records technical operating logs and
traces: your user identifier (a random ID, not your email address), your app's platform
and version, when you performed which kind of action (e.g. "ticked off an item"), error codes and durations. This includes
which sign-in provider you used, which kind of email we sent you (e.g. a sign-up code),
when and how long your devices were connected for live updates, and how many of them
received a change. They don't contain content such as item names, email addresses,
passwords or codes. We also collect figures without any personal reference, such as how
long requests take, how often an error occurs or how large the database is.
{% if operator.observability_provider %}
{{ operator.observability_provider }} runs the logging system for us.
{% else %}
We run the logging system ourselves.
{% endif %}
Logs and traces are deleted after {{ operator.log_retention_days }} days.
{% endif %}

When something goes wrong, the app shows a reference number; it helps us find the error
and contains no data about you.

## 3. Legal bases

- Account, lists, sharing, shop order and emails: Art. 6(1)(b) GDPR (providing the app you
  want to use).
- Rate limiting{% if operator.reverse_proxy_logs or telemetry %} and logs{% endif %}{% if telemetry %} including traces{% endif %}:
  Art. 6(1)(f) GDPR (our legitimate interest in a secure, working service).

## 4. Storage on your device

The app only stores what it needs to work on your device: your session token, a device
identifier, an offline copy of your lists, your language, and this privacy policy and the
legal notice. Under § 25(2) no. 2 TDDDG this needs no consent. We use no cookies, no
analytics or tracking tools, and load no content from third parties, not even fonts.

## 5. Recipients

{% if operator.hosting_provider or operator.email_provider or (telemetry and operator.observability_provider) or oidc_providers %}
{% if operator.hosting_provider %}
- {{ operator.hosting_provider }}, which runs the servers for us (processor).
{% endif %}
{% if operator.email_provider %}
- {{ operator.email_provider }}, which delivers our emails (processor).
{% endif %}
{% if telemetry and operator.observability_provider %}
- {{ operator.observability_provider }}, which runs our logging system (processor).
{% endif %}
{% for provider in oidc_providers %}
- {{ provider }}, if you sign in through it.
{% endfor %}
{% else %}
We run the servers and email delivery ourselves and pass no data on to others.
{% endif %}

No data is transferred to countries outside the EU.

## 6. Retention

- Sessions: until you sign out, otherwise {{ session_days }} days after last use.
- Guest accounts: {{ session_days }} days after last use.
- Accounts with all lists, purchase history and sign-in data: until you delete your account
  in the account settings or ask us to. Lists and shops you share with others remain for
  the other members; your purchase history is deleted.
- Codes from emails: after {{ code_minutes }} minutes at most.
{% if telemetry or operator.reverse_proxy_logs %}
- Logs{% if telemetry %} and traces{% endif %}: {{ operator.log_retention_days }} days, so after deleting
  your account, your entries in them are gone within {{ operator.log_retention_days }} days
  at most.
{% endif %}

## 7. Your rights

You have the right of access (Art. 15), rectification (Art. 16), erasure (Art. 17),
restriction of processing (Art. 18), data portability (Art. 20) and to object to processing
based on legitimate interests (Art. 21). Write to
[{{ operator.email }}](mailto:{{ operator.email }}) for any of these. You can also change
your email address and delete your account yourself in the app's account settings.

You can also lodge a complaint with a data protection supervisory authority, such as
{{ operator.supervisory_authority }}.

## 8. Obligation to provide data

Without an email address and sign-in details we can't create an account; the app can then
only be used as a guest on one device.

Last updated: {{ operator.last_updated }}
