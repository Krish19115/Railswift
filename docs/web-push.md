# Web push setup

RailSwift sends browser push reminders to opted-in web clients. Subscription endpoints and encryption keys are encrypted in the database; the private VAPID key and the subscription encryption key must stay in server-side secrets. Subscription endpoints are accepted only for HTTPS endpoints on supported browser push services.

## Configure the server

Install backend requirements and run migrations. Generate a VAPID key pair in a private directory with the `vapid --gen` command from `py-vapid`. The public application server key is printed by `vapid --applicationServerKey`; keep the PEM private key out of Git. Generate the database encryption key with:

```powershell
python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())"
```

Set these values in the root `.env`:

```dotenv
WEB_PUSH_PUBLIC_KEY=<applicationServerKey output>
WEB_PUSH_PRIVATE_KEY=<absolute path to the private PEM file>
WEB_PUSH_SUBJECT=mailto:<maintainer email>
WEB_PUSH_ENCRYPTION_KEY=<generated Fernet key>
```

Back up the VAPID and encryption keys in a secret manager. Losing the encryption key prevents delivery to saved subscriptions; rotating it requires resubscribing browsers. Keep the VAPID pair stable or all existing browser subscriptions must be recreated.

## Enable from the browser

Sign in, open **Plans & reminders**, then select **Enable push**. The browser asks permission only after that user action. Push requires a secure context (HTTPS, or localhost for development). The service worker displays the notification and opens the planner when selected.

Due reminders attempt configured email and any registered browser subscriptions independently. Notification history records each channel result. Android push delivery is still pending; Android continues to use the email reminder flow.
