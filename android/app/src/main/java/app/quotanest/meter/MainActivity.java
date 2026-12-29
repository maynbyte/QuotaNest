package app.quotanest.meter;

import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Bundle;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.text.InputType;
import android.util.Base64;
import android.view.View;
import android.view.WindowManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.Toast;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;
import org.json.JSONException;
import org.json.JSONObject;

/** Android-only bridge for Keystore encryption, direct HTTPS sync, secure prompts, and share intents. */
public class MainActivity extends FlutterActivity {
    static final String ALIAS = "quotanest-v1";
    static final int B64 = Base64.URL_SAFE | Base64.NO_WRAP | Base64.NO_PADDING;

    private final ExecutorService pool = Executors.newFixedThreadPool(3);
    private final Map<String, String> pending = new ConcurrentHashMap<>();
    private SharedPreferences prefs;
    private MethodChannel channel;
    private volatile String pendingShare;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        prefs = getSharedPreferences("usage", MODE_PRIVATE);
        captureShare(getIntent());
        super.onCreate(savedInstanceState);
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        captureShare(intent);
        String shared = pendingShare;
        if (shared != null && channel != null) {
            pendingShare = null;
            runOnUiThread(() -> {
                if (!isFinishing() && !isDestroyed() && channel != null) {
                    channel.invokeMethod("sharedText", shared);
                }
            });
        }
    }

    @Override
    protected void onDestroy() {
        pool.shutdownNow();
        super.onDestroy();
    }

    private void captureShare(Intent intent) {
        if (intent == null || !Intent.ACTION_SEND.equals(intent.getAction())) return;
        CharSequence seq = intent.getCharSequenceExtra(Intent.EXTRA_TEXT);
        if (seq == null) return;
        String text = seq.toString().trim();
        if (text.isEmpty()) return;
        if (text.length() > 20000) text = text.substring(0, 20000);
        pendingShare = text;
    }

    @Override
    public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        if (prefs == null) prefs = getSharedPreferences("usage", MODE_PRIVATE);
        channel = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "quotanest/native");
        channel.setMethodCallHandler((call, result) -> {
            switch (call.method) {
                case "load":
                    pool.execute(() -> {
                        String raw = prefs.getString("state", "");
                        runOnUiThread(() -> result.success(raw));
                    });
                    return;
                case "save": {
                    String json = call.arguments instanceof String ? (String) call.arguments : "";
                    pool.execute(() -> {
                        boolean ok = json.length() < 2000000 && prefs.edit().putString("state", json).commit();
                        runOnUiThread(() -> result.success(ok));
                    });
                    return;
                }
                case "open":
                    browser(Provider.dashboard(call.arguments instanceof String ? (String) call.arguments : ""));
                    result.success(null);
                    return;
                case "readClipboard":
                    result.success(readClipboard());
                    return;
                case "takePendingShare": {
                    String shared = pendingShare;
                    pendingShare = null;
                    result.success(shared);
                    return;
                }
                case "connect": {
                    String id = call.argument("id");
                    String p = call.argument("provider");
                    boolean oauth = Boolean.TRUE.equals(call.argument("oauth"));
                    if (!valid(id) || p == null || (oauth && !p.equals("router"))) {
                        reply(result, null, "Invalid connection request.");
                        return;
                    }
                    prompt(id, p, oauth, result);
                    return;
                }
                case "connectFeed": {
                    String id = call.argument("id");
                    String url = call.argument("url");
                    boolean withToken = Boolean.TRUE.equals(call.argument("withToken"));
                    if (!valid(id)) {
                        reply(result, null, "Invalid tracker ID.");
                        return;
                    }
                    try {
                        Provider.validateFeedUrl(url);
                    } catch (Provider.Problem e) {
                        reply(result, null, e.getMessage());
                        return;
                    }
                    if (withToken) promptFeedToken(id, url.trim(), result);
                    else fetchFeed(id, url.trim(), null, false, result);
                    return;
                }
                case "accept": {
                    String id = call.argument("id");
                    String p = call.argument("provider");
                    if (!valid(id) || p == null) {
                        result.success(false);
                        return;
                    }
                    String tag = p + "_" + id;
                    String sealed = pending.remove(tag);
                    result.success(sealed != null && prefs.edit().putString(tag, sealed).commit());
                    return;
                }
                case "acceptFeed": {
                    String id = call.argument("id");
                    boolean hasToken = Boolean.TRUE.equals(call.argument("hasToken"));
                    if (!valid(id)) {
                        result.success(false);
                        return;
                    }
                    String tag = "feed_" + id;
                    if (!hasToken) {
                        pending.remove(tag);
                        result.success(prefs.edit().remove(tag).commit());
                        return;
                    }
                    String sealed = pending.remove(tag);
                    result.success(sealed != null && prefs.edit().putString(tag, sealed).commit());
                    return;
                }
                case "forget": {
                    String id = call.argument("id");
                    String p = call.argument("provider");
                    if (valid(id) && p != null) {
                        pending.remove(p + "_" + id);
                        pending.remove("feed_" + id);
                        prefs.edit().remove(p + "_" + id).remove("feed_" + id).commit();
                    }
                    result.success(null);
                    return;
                }
                case "sync": {
                    String id = call.argument("id");
                    String p = call.argument("provider");
                    if (!valid(id) || p == null) {
                        reply(result, null, "Invalid tracker ID.");
                        return;
                    }
                    fetch(id, p, null, null, result);
                    return;
                }
                case "syncFeed": {
                    String id = call.argument("id");
                    String url = call.argument("url");
                    boolean hasToken = Boolean.TRUE.equals(call.argument("hasToken"));
                    if (!valid(id) || url == null) {
                        reply(result, null, "Invalid tracker ID.");
                        return;
                    }
                    fetchFeed(id, url, null, hasToken, result);
                    return;
                }
                case "limits": {
                    String id = call.argument("id");
                    String p = call.argument("provider");
                    String project = call.argument("project");
                    if (!valid(id) || !("openai".equals(p) || "anthropic".equals(p))) {
                        reply(result, null, "Rate limits are only available for OpenAI and Anthropic API accounts.");
                        return;
                    }
                    String proj = project == null ? "" : project;
                    pool.execute(() -> {
                        try {
                            JSONObject data = Provider.limits(p, unlock(p + "_" + id), proj);
                            reply(result, data, "");
                        } catch (Provider.Problem e) {
                            reply(result, null, e.getMessage());
                        } catch (Exception e) {
                            reply(result, null, "Could not load rate limits. Check your connection and permissions.");
                        }
                    });
                    return;
                }
                default:
                    result.notImplemented();
            }
        });
    }

    private String readClipboard() {
        try {
            ClipboardManager cm = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
            if (cm != null && cm.hasPrimaryClip()) {
                ClipData clip = cm.getPrimaryClip();
                if (clip != null && clip.getItemCount() > 0) {
                    CharSequence cs = clip.getItemAt(0).coerceToText(this);
                    if (cs != null) {
                        String s = cs.toString();
                        return s.length() > 20000 ? s.substring(0, 20000) : s;
                    }
                }
            }
        } catch (Exception ignored) {}
        return "";
    }

    private void browser(String url) {
        if (url == null) return;
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
        } catch (ActivityNotFoundException e) {
            Toast.makeText(this, "No web browser installed", Toast.LENGTH_LONG).show();
        }
    }

    private synchronized SecretKey master() throws Exception {
        KeyStore ks = KeyStore.getInstance("AndroidKeyStore");
        ks.load(null);
        if (ks.containsAlias(ALIAS)) return (SecretKey) ks.getKey(ALIAS, null);
        KeyGenerator kg = KeyGenerator.getInstance("AES", "AndroidKeyStore");
        kg.init(new KeyGenParameterSpec.Builder(
                ALIAS, KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
            .setKeySize(256)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .build());
        return kg.generateKey();
    }

    private String seal(String tag, String value) throws Exception {
        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.ENCRYPT_MODE, master());
        cipher.updateAAD(tag.getBytes(StandardCharsets.UTF_8));
        return Base64.encodeToString(cipher.getIV(), B64) + "."
            + Base64.encodeToString(cipher.doFinal(value.getBytes(StandardCharsets.UTF_8)), B64);
    }

    private String unlock(String tag) throws Exception {
        String[] parts = prefs.getString(tag, "").split("\\.");
        Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.DECRYPT_MODE, master(), new GCMParameterSpec(128, Base64.decode(parts[0], B64)));
        cipher.updateAAD(tag.getBytes(StandardCharsets.UTF_8));
        return new String(cipher.doFinal(Base64.decode(parts[1], B64)), StandardCharsets.UTF_8);
    }

    private static boolean valid(String id) {
        return id != null && id.matches("[a-z0-9]{6,42}");
    }

    private void promptFeedToken(String id, String url, MethodChannel.Result result) {
        EditText input = new EditText(this);
        input.setSingleLine(true);
        input.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        input.setHint("Bearer token");
        FrameLayout box = new FrameLayout(this);
        int pad = (int) (getResources().getDisplayMetrics().density * 20);
        box.setPadding(pad, 0, pad, 0);
        box.addView(input);
        final boolean[] answered = {false};
        AlertDialog dialog = new AlertDialog.Builder(this)
            .setTitle("Auto-sync token")
            .setMessage("The Bearer token will be encrypted with Android Keystore and sent only to your selected HTTPS endpoint.")
            .setView(box)
            .setPositiveButton("Connect", null)
            .setNegativeButton("Cancel", (d, i) -> {
                if (!answered[0]) {
                    answered[0] = true;
                    reply(result, null, "cancel");
                }
            })
            .setOnCancelListener(d -> {
                if (!answered[0]) {
                    answered[0] = true;
                    reply(result, null, "cancel");
                }
            })
            .create();
        if (dialog.getWindow() != null) {
            dialog.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        }
        dialog.show();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String val = input.getText().toString().trim();
            if (!val.matches("[!-~]{4,2048}")) {
                input.setError("Paste a valid token without spaces.");
                return;
            }
            answered[0] = true;
            input.setText("");
            dialog.dismiss();
            fetchFeed(id, url, val, true, result);
        });
    }

    private void prompt(String id, String p, boolean oauth, MethodChannel.Result result) {
        String name;
        try {
            name = Provider.title(p);
        } catch (Exception e) {
            reply(result, null, "Unknown provider.");
            return;
        }
        boolean admin = p.equals("openai") || p.equals("anthropic");
        String verifier;
        if (oauth) {
            try {
                byte[] random = new byte[32];
                new SecureRandom().nextBytes(random);
                verifier = Base64.encodeToString(random, B64);
                String challenge = Base64.encodeToString(
                    MessageDigest.getInstance("SHA-256").digest(verifier.getBytes(StandardCharsets.US_ASCII)), B64);
                browser("https://openrouter.ai/auth?code_challenge=" + challenge
                    + "&code_challenge_method=S256&key_label=QuotaNest&limit=1");
            } catch (Exception e) {
                reply(result, null, "Could not start sign-in.");
                return;
            }
        } else {
            verifier = null;
        }
        EditText input = new EditText(this);
        input.setSingleLine(true);
        input.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        input.setHint(oauth ? "One-time code" : admin ? "Organization admin key" : "API key");
        FrameLayout box = new FrameLayout(this);
        int pad = (int) (getResources().getDisplayMetrics().density * 20);
        box.setPadding(pad, 0, pad, 0);
        box.addView(input);
        final boolean[] answered = {false};
        AlertDialog dialog = new AlertDialog.Builder(this)
            .setTitle(name)
            .setMessage(oauth
                ? "After signing in, paste the code from OpenRouter within 10 minutes. This creates a new key."
                : (admin ? "Admin keys grant broad access. Use only on a trusted device. " : "")
                    + "The key will be encrypted on this phone and sent only to " + name + ".")
            .setView(box)
            .setPositiveButton("Connect", null)
            .setNegativeButton("Cancel", (d, i) -> {
                if (!answered[0]) {
                    answered[0] = true;
                    reply(result, null, "cancel");
                }
            })
            .setOnCancelListener(d -> {
                if (!answered[0]) {
                    answered[0] = true;
                    reply(result, null, "cancel");
                }
            })
            .create();
        if (dialog.getWindow() != null) {
            dialog.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        }
        dialog.show();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String val = input.getText().toString().trim();
            if (!val.matches("[!-~]{6,2048}")) {
                input.setError("Paste a complete value without spaces.");
                return;
            }
            if (!oauth && ((val.startsWith("sk-ant-") && !p.equals("anthropic"))
                    || (val.startsWith("sk-or-") && !p.equals("router"))
                    || (val.startsWith("sk-admin-") && !p.equals("openai")))) {
                input.setError("This looks like a key from another provider.");
                return;
            }
            answered[0] = true;
            input.setText("");
            dialog.dismiss();
            fetch(id, p, val, verifier, result);
        });
    }

    private void fetch(String id, String p, String value, String verifier, MethodChannel.Result result) {
        pool.execute(() -> {
            String tag = p + "_" + id;
            try {
                String key = value == null ? unlock(tag) : verifier == null ? value : Provider.exchange(value, verifier);
                JSONObject report = Provider.report(p, key);
                if (value != null) pending.put(tag, seal(tag, key));
                reply(result, report, "");
            } catch (Provider.Problem e) {
                reply(result, null, e.getMessage());
            } catch (IOException e) {
                reply(result, null, "Cannot reach the provider. Check your connection and retry.");
            } catch (JSONException e) {
                reply(result, null, "Unexpected provider report. Please retry later.");
            } catch (Exception e) {
                reply(result, null, "Could not access the protected key. Reconnect this account.");
            }
        });
    }

    private void fetchFeed(String id, String url, String newToken, boolean hasToken, MethodChannel.Result result) {
        pool.execute(() -> {
            String tag = "feed_" + id;
            try {
                String token = newToken != null ? newToken : (hasToken ? unlock(tag) : null);
                JSONObject report = Provider.fetchFeed(url, token);
                if (newToken != null) pending.put(tag, seal(tag, newToken));
                reply(result, report, "");
            } catch (Provider.Problem e) {
                reply(result, null, e.getMessage());
            } catch (IOException e) {
                reply(result, null, "Cannot reach the auto-sync endpoint. Check the URL and connection.");
            } catch (JSONException e) {
                reply(result, null, "Endpoint did not return valid JSON. Check the response format.");
            } catch (Exception e) {
                reply(result, null, "Could not access the saved token. Reconnect this tracker.");
            }
        });
    }

    private void reply(MethodChannel.Result result, JSONObject report, String err) {
        Map<String, Object> payload = new HashMap<>();
        if (report != null) payload.put("raw", report.toString());
        if (err != null && !err.isEmpty()) payload.put("error", err);
        runOnUiThread(() -> result.success(payload));
    }
}
