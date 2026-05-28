# Public Release Checklist

Use this checklist before publishing this repository publicly.

## 1) Local Secret Hygiene

- Confirm no local secret files are tracked:
  - `android/app/google-services.json`
  - `ios/Runner/GoogleService-Info.plist`
  - service account JSON files
  - `.env*` files (except `.env.example`)
- Run a secret scan:
  - `rg "AIza|BEGIN PRIVATE KEY|app_password|service_account|token|password" .`

## 2) Flutter Runtime Configuration

Provide Firebase values through `--dart-define`:

- `FIREBASE_API_KEY`
- `FIREBASE_AUTH_DOMAIN`
- `FIREBASE_DATABASE_URL`
- `FIREBASE_PROJECT_ID`
- `FIREBASE_STORAGE_BUCKET`
- `FIREBASE_MESSAGING_SENDER_ID`
- `FIREBASE_APP_ID`
- `FIREBASE_MEASUREMENT_ID`

Example:

```bash
flutter run \
  --dart-define=FIREBASE_API_KEY=... \
  --dart-define=FIREBASE_AUTH_DOMAIN=... \
  --dart-define=FIREBASE_DATABASE_URL=... \
  --dart-define=FIREBASE_PROJECT_ID=... \
  --dart-define=FIREBASE_STORAGE_BUCKET=... \
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=... \
  --dart-define=FIREBASE_APP_ID=... \
  --dart-define=FIREBASE_MEASUREMENT_ID=...
```

## 3) CI / Automation Secrets

Configure these GitHub repository secrets:

- `ALERT_REPORT_BOT`
- `FIREBASE_DATABASE_URL`
- `GMAIL_USER`
- `GMAIL_APP_PASSWORD`
- `REPORT_RECIPIENTS` (optional)

Other jobs that read Firebase also require `FIREBASE_SERVICE_ACCOUNT`.

## 4) Cloud Functions / Scripts

- Set `FIREBASE_DATABASE_URL` in your Functions runtime environment.
- Set `GMAIL_USER` and `GMAIL_APP_PASSWORD` for weekly report jobs.
- Keep service account credentials outside source control.

## 5) Final Publish Steps

- Run lint/tests/build locally.
- Verify `git status` includes only intended source + docs changes.
- Ensure README setup matches the new env-driven flow.
- Push to GitHub, set repository visibility to public, and verify Actions secrets.
