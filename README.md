# QuotaNest 1.0

A small Android usage dashboard with a native Java host, an offline interface and direct HTTPS requests. The app requires Android 8.0 or newer with an up-to-date Android System WebView. Only the Internet permission is requested.

## First use

Open **Try demo** for a temporary dashboard. Exit the demo to start your own data. Add a subscription or an API connection. Select a card to edit, disconnect or record a new reading.

### Subscriptions

Choose ChatGPT, Codex, Claude, Gemini, Antigravity, Copilot, Cursor or Other provider. These are manually updated counters. Open the provider’s dashboard or settings to find the amount used or left. You can paste a single percentage such as “72% left”. Choose a date in device time and a schedule. Create multiple trackers for different windows or model groups.

A scheduled manual reset clears local usage when the app next runs or while it is open. Use One time for windows that restart with the next request. Fixed schedules cannot reproduce a rolling limit. Use a single tracker for a shared quota to avoid duplicate entries. No background service or push notifications are included.

### Connected accounts

- **OpenAI API** reads organization completions token usage for the UTC month with an organization admin key. Open **View model rate limits** and select a project to see its configured token and request limits per minute.
- **Anthropic API** reads organization Messages usage for the UTC month with a Claude Console admin key, including cached tokens. **View model rate limits** requests the organization’s configured limits by model group.
- **OpenRouter** reads a key’s spend, cap, remaining credit and reset interval. Use an existing key to see its activity. Browser sign-in with PKCE authorizes a new key, which starts with no usage and can spend credits. Set a cap on the provider site. Return to the app and paste its one-time code. If Android closes the app during sign-in, start again and remove any unused keys at OpenRouter.
- **DeepSeek API** reads the available API balance. No token usage is inferred from a balance.

Monthly token budgets are optional personal targets. They have no effect on provider enforcement. A per-minute limit is a configured ceiling, not an estimate of current remaining capacity. Organization reporting can lag. The app checks for new usage about every five minutes while open, on resume if due, or when refreshed manually. Model rate limits are read on demand. A failed sync retains the previous reading.

## Privacy and keys

No app server, tracking SDK, password entry or session-cookie import is used. Only use API keys you are authorized to use on this device. Admin credentials have broad privileges. Do not send them in chat or enter them as tracker labels. Enter them only in the Android credential dialog on a trusted phone. The app stores each key with AES-GCM using Android Keystore. Ordinary usage and up to 240 history entries live in private app preferences. Android backup is disabled. Removing a connection erases the local credential and tracker history. Revoke unwanted keys on the provider site. Clearing app storage or uninstalling removes local data.

## Build

Use Linux or WSL with a JDK 17 or 21, zip, Android SDK platform 35 and Build Tools 35.0.0. The optional ECJ variable may point to the Eclipse Java compiler JAR. Keep your own keystore and password private. The original signing key is excluded. A build signed with a different key cannot update the distributed APK in place.

```bash
export PATH="$ANDROID_HOME/build-tools/35.0.0:$PATH"
export ANDROID_JAR="$ANDROID_HOME/platforms/android-35/android.jar"
export KEYSTORE="$HOME/quotanest.p12"
read -rsp 'Signing password ' STOREPASS
export STOREPASS
# Only for the initial creation of your own keystore
keytool -genkeypair -alias quotanest -keystore "$KEYSTORE" -storepass:env STOREPASS -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=QuotaNest"
bash build.sh
unset STOREPASS
```

The build writes the signed APK to out/QuotaNest.apk. To verify calculations and browser interactions with fixture data, run these commands from the project directory. The UI test uses the Python Playwright package and a Chromium executable.

```bash
TZ=Asia/Manila node tests/model.cjs
TZ=America/New_York node tests/model.cjs
CHROME=/usr/bin/chromium python3 tests/ui.py
```

## Provider references

- [OpenAI usage](https://developers.openai.com/api/reference/resources/admin/subresources/organization/subresources/usage/methods/completions/) and [projects](https://developers.openai.com/api/reference/typescript/resources/admin/subresources/organization)
- [Anthropic usage](https://platform.claude.com/docs/en/manage-claude/usage-cost-api) and [rate limits](https://platform.claude.com/docs/en/manage-claude/rate-limits-api)
- [OpenRouter key limits](https://openrouter.ai/docs/api_reference/limits) and [OAuth](https://openrouter.ai/docs/guides/overview/auth/oauth)
- [DeepSeek balance](https://api-docs.deepseek.com/api/get-user-balance/)

