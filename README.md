# QuotaNest

An offline-first Android AI usage dashboard built with Flutter, a native Java `FlutterActivity` host, Android Keystore encryption, and direct HTTPS requests. Zero third-party Dart packages are required. Android 8.0 or newer is required, and only the `INTERNET` permission is requested.

## First use

Open **Try demo** for a temporary dashboard. Exit the demo to start your own data. Add a subscription or an API connection. Select a card to edit, disconnect or record a new reading. Use the top-right icons for Smart Import, manual refresh, dark mode, and privacy details.

### Subscriptions

Choose ChatGPT, Codex, Claude, Gemini, Antigravity, Copilot, Cursor or Other provider. Because consumer AI subscriptions do not expose an official public usage API, QuotaNest supports three ways to track them:

1. **Smart Share & Clipboard Paste** — Select usage text in your browser or CLI (for example Codex `/status`, Claude `Settings → Usage`, GitHub Copilot billing, or Cursor dashboard) and choose **Share → QuotaNest**, or copy it and tap **Smart import** / **Paste from clipboard**. QuotaNest extracts usage percentages, ratios, currency amounts, and reset timestamps/countdowns across one or multiple windows at once.
2. **Automatic JSON Sync (`Auto-sync URL`)** — Switch a subscription tracker to **Auto-sync URL** and point it to your own HTTPS JSON endpoint (with an optional Bearer token encrypted in Android Keystore). QuotaNest polls the endpoint automatically every 5 minutes while open, on resume, and on manual refresh—just like connected API accounts.
   - Single-tracker JSON example:
     ```json
     {"used": 42, "limit": 100, "unit": "percent", "cycle": "five", "resets_at": "2026-12-27T18:00:00Z"}
     ```
   - Multi-tracker JSON example (select an entry via **Entry key**):
     ```json
     {"trackers": [
       {"key": "codex-5h", "provider": "codex", "label": "5-hour limit", "remaining_percent": 64, "cycle": "five", "reset_in_seconds": 7200},
       {"key": "codex-weekly", "provider": "codex", "label": "Weekly", "used_percent": 28, "cycle": "weekly", "resets_at": "2027-01-01T00:00:00Z"}
     ]}
     ```
   - Accepted usage fields: `used`, `remaining`/`left` (with `limit`), `used_percent`/`percent_used`, or `remaining_percent`/`percent_left`. Optional fields: `unit`, `limit`, `cycle`, `resets_at`/`reset_at`/`next`, `reset_in_seconds`, `label`, `details`, and `balance`.
3. **Manual entry** — Enter or paste a single reading (such as `72% left`) and a scheduled reset in device time.

A scheduled manual reset clears local usage when the app next runs or while it is open. Use One time for windows that restart with the next request. Fixed schedules cannot reproduce a rolling limit. Use a single tracker for a shared quota to avoid duplicate entries. No background service or push notifications are included.

### Connected accounts

- **OpenAI API** reads organization completions token usage for the UTC month with an organization admin key. Open **View model rate limits** and select a project to see its configured token and request limits per minute.
- **Anthropic API** reads organization Messages usage for the UTC month with a Claude Console admin key, including cached tokens. **View model rate limits** requests the organization’s configured limits by model group.
- **OpenRouter** reads a key’s spend, cap, remaining credit and reset interval. Use an existing key to see its activity. Browser sign-in with PKCE authorizes a new key, which starts with no usage and can spend credits. Set a cap on the provider site. Return to the app and paste its one-time code. If Android closes the app during sign-in, start again and remove any unused keys at OpenRouter.
- **DeepSeek API** reads the available API balance. No token usage is inferred from a balance.

Monthly token budgets are optional personal targets. They have no effect on provider enforcement. A per-minute limit is a configured ceiling, not an estimate of current remaining capacity. Organization reporting can lag. The app checks for new usage about every five minutes while open, on resume if due, or when refreshed manually. Model rate limits are read on demand. A failed sync retains the previous reading.

## Privacy and keys

No app server, tracking SDK, password entry or session-cookie import is used. Only use API keys or auto-sync endpoints you are authorized to use on this device. Admin credentials have broad privileges. Do not send them in chat or enter them as tracker labels. Enter them only in the native `FLAG_SECURE` Android credential dialog on a trusted phone. The app stores each API key and optional auto-sync Bearer token with AES-GCM using Android Keystore (`quotanest-v1`). Auto-sync endpoints require HTTPS. Ordinary usage and up to 240 history entries live in private app preferences (`usage`). Android backup is disabled. Removing a connection or tracker erases its local credential and tracker history. Revoke unwanted keys on the provider site. Clearing app storage or uninstalling removes local data.

## Build and test

Use Flutter 3.35.7+, Java 21, and the Android SDK with platform 35 and build tools 35.0.0. Android 8.0 (API 26) or newer is required.

```sh
flutter pub get
dart analyze lib test
flutter test --no-pub
flutter build apk --release --no-pub
```

The local output is `build/app/outputs/flutter-apk/app-release.apk`. Without a production keystore it uses the local Android debug signing identity for testing. Android updates require the same application ID (`app.quotanest.meter`) and signing identity, with an increasing build number.

Pushes to `main` and pull requests run `dart analyze`, `flutter test`, and upload a preview APK artifact (`QuotaNest-apk`). Tags beginning with `v` use the release secrets below and publish `QuotaNest.apk` through GitHub Actions (`.github/workflows/android.yml`).

- `QUOTANEST_KEYSTORE_BASE64` (or legacy `KEYSTORE_BASE64`) contains the base64 representation of a private Android keystore.
- `QUOTANEST_STORE_PASSWORD` (or legacy `KEYSTORE_PASSWORD`), `QUOTANEST_KEY_PASSWORD` (optional for PKCS12), and `QUOTANEST_ALIAS` (defaults to `quotanest`) describe the signing key.
- For a local production build set `QUOTANEST_KEYSTORE` to the absolute keystore path instead of supplying the base64 value.

## Code map

- `lib/model.dart` defines provider metadata, usage calculations, rollover rules, Smart Share/Paste parsing, JSON feed parsing, and `QuotaStore` backed by the `quotanest/native` `MethodChannel`.
- `lib/art.dart` draws the QuotaNest brand mark, hero orbit illustration, and all 12 provider logos with `CustomPainter`.
- `lib/main.dart`, `lib/detail.dart`, and `lib/forms.dart` implement the Material 3 light/dark dashboard, reset schedule, activity log, tracker details, rate limits, manual/auto-sync/API forms, and Smart Import flow.
- `android/app/src/main/java/app/quotanest/meter/MainActivity.java` and `Provider.java` handle Android Keystore AES-GCM encryption, `FLAG_SECURE` credential dialogs, direct HTTPS requests, `SharedPreferences` storage, clipboard reads, and `ACTION_SEND` share intents.
- `test/quotanest_test.dart` exercises the domain parsers, rollover math, and Flutter UI flows with a simulated `quotanest/native` method channel.

## Provider references

- [OpenAI usage](https://developers.openai.com/api/reference/resources/admin/subresources/organization/subresources/usage/methods/completions/) and [projects](https://developers.openai.com/api/reference/typescript/resources/admin/subresources/organization)
- [Anthropic usage](https://platform.claude.com/docs/en/manage-claude/usage-cost-api) and [rate limits](https://platform.claude.com/docs/en/manage-claude/rate-limits-api)
- [OpenRouter key limits](https://openrouter.ai/docs/api_reference/limits) and [OAuth](https://openrouter.ai/docs/guides/overview/auth/oauth)
- [DeepSeek balance](https://api-docs.deepseek.com/api/get-user-balance/)
