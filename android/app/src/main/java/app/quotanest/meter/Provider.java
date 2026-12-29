package app.quotanest.meter;

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.time.*;
import javax.net.ssl.HttpsURLConnection;
import org.json.*;

final class Provider {
    static String title(String p) {
        switch (p) {
            case "openai": return "OpenAI API";
            case "anthropic": return "Anthropic API";
            case "router": return "OpenRouter";
            case "deep": return "DeepSeek API";
            default: throw new IllegalArgumentException();
        }
    }

    static String dashboard(String p) {
        switch (p) {
            case "chat":
            case "codex": return "https://chatgpt.com/codex/settings/usage";
            case "claude": return "https://claude.ai/settings/usage";
            case "gemini": return "https://gemini.google.com/app";
            case "copilot": return "https://github.com/settings/billing/usage";
            case "antigravity": return "https://antigravity.google/";
            case "cursor": return "https://cursor.com/dashboard?tab=usage";
            case "router": return "https://openrouter.ai/settings/keys";
            case "deep": return "https://platform.deepseek.com/usage";
            case "openai": return "https://platform.openai.com/usage";
            case "anthropic": return "https://platform.claude.com/usage";
            default: return null;
        }
    }

    static class Problem extends Exception {
        private static final long serialVersionUID = 1L;
        Problem(String reason) { super(reason); }
    }

    private static JSONObject request(String url, String key, JSONObject body) throws Exception {
        HttpsURLConnection h = (HttpsURLConnection) URI.create(url).toURL().openConnection();
        h.setUseCaches(false);
        h.setInstanceFollowRedirects(false);
        h.setConnectTimeout(12000);
        h.setReadTimeout(16000);
        h.setRequestProperty("User-Agent", "QuotaNest/1.1 Android");
        h.setRequestProperty("Accept", "application/json");
        try {
            if (body != null) {
                h.setRequestMethod("POST");
                h.setDoOutput(true);
                h.setRequestProperty("Content-Type", "application/json");
                try (OutputStream stream = h.getOutputStream()) {
                    stream.write(body.toString().getBytes(StandardCharsets.UTF_8));
                }
            } else if (key != null && !key.isEmpty()) {
                if ("api.anthropic.com".equals(h.getURL().getHost())) {
                    h.setRequestProperty("x-api-key", key);
                    h.setRequestProperty("anthropic-version", "2026-10-21");
                } else {
                    h.setRequestProperty("Authorization", "Bearer " + key);
                }
            }
            int code = h.getResponseCode();
            if (code != 200 && code != 201) {
                if (body != null) {
                    throw new Problem("Code rejected. Start sign-in again and paste the new code within 10 minutes.");
                }
                if (code == 401 || code == 403) {
                    throw new Problem("Access denied. Check the key and its reporting permissions.");
                }
                if (code == 429) {
                    throw new Problem("Provider rate limit reached. Try again later.");
                }
                throw new Problem("Provider returned HTTP " + code + ". Try again later.");
            }
            try (InputStream stream = h.getInputStream()) {
                ByteArrayOutputStream out = new ByteArrayOutputStream();
                byte[] buffer = new byte[8192];
                int n;
                while ((n = stream.read(buffer)) != -1) {
                    if (out.size() + n > 2000000) {
                        throw new Problem("Report is too large to display.");
                    }
                    out.write(buffer, 0, n);
                }
                String text = out.toString("UTF-8").trim();
                if (text.startsWith("[")) {
                    return new JSONObject().put("trackers", new JSONArray(text));
                }
                return new JSONObject(text);
            }
        } finally {
            h.disconnect();
        }
    }

    static void validateFeedUrl(String url) throws Problem {
        if (url == null) throw new Problem("Enter an HTTPS endpoint URL.");
        String u = url.trim();
        if (u.isEmpty() || u.length() > 2048 || u.matches(".*\\s.*")) {
            throw new Problem("Enter a valid HTTPS endpoint URL without spaces.");
        }
        URI uri;
        try {
            uri = URI.create(u);
        } catch (IllegalArgumentException e) {
            throw new Problem("Enter a valid HTTPS endpoint URL.");
        }
        if (!"https".equalsIgnoreCase(uri.getScheme()) || uri.getHost() == null || uri.getHost().isEmpty()) {
            throw new Problem("Auto-sync endpoints must use HTTPS.");
        }
        if (uri.getUserInfo() != null) {
            throw new Problem("Do not put credentials in the URL. Use the Bearer token option instead.");
        }
    }

    static JSONObject fetchFeed(String url, String token) throws Exception {
        validateFeedUrl(url);
        return request(url.trim(), token, null);
    }

    static JSONObject limits(String p, String key, String project) throws Exception {
        if (p.equals("anthropic")) {
            return request("https://api.anthropic.com/v1/organizations/rate_limits", key, null);
        }
        if (!p.equals("openai") || !project.matches("[A-Za-z0-9_-]{0,120}")) {
            throw new Problem("Invalid project.");
        }
        String base = "https://api.openai.com/v1/organization/projects"
            + (project.isEmpty() ? "" : "/" + project + "/rate_limits") + "?limit=100";
        JSONArray list = new JSONArray();
        String cursor = "";
        for (int step = 0; step < 10; step++) {
            JSONObject json = request(base + cursor, key, null);
            JSONArray a = json.getJSONArray("data");
            for (int i = 0; i < a.length(); i++) {
                JSONObject e = a.getJSONObject(i);
                if (project.isEmpty()) {
                    list.put(new JSONObject().put("id", e.getString("id")).put("name", e.getString("name")));
                } else {
                    list.put(new JSONObject()
                        .put("model", e.getString("model"))
                        .put("tpm", e.getLong("max_tokens_per_1_minute"))
                        .put("rpm", e.getLong("max_requests_per_1_minute")));
                }
            }
            if (!json.optBoolean("has_more")) return new JSONObject().put("data", list);
            cursor = "&after=" + URLEncoder.encode(json.getString("last_id"), "UTF-8");
        }
        throw new Problem("Too many active results. Check the provider dashboard.");
    }

    static String exchange(String code, String verifier) throws Exception {
        JSONObject body = new JSONObject()
            .put("code", code)
            .put("code_verifier", verifier)
            .put("code_challenge_method", "S256");
        return request("https://openrouter.ai/api/v1/auth/keys", null, body).getString("key");
    }

    static JSONObject report(String p, String key) throws Exception {
        if (p.equals("router")) return request("https://openrouter.ai/api/v1/key", key, null);
        if (p.equals("deep")) return request("https://api.deepseek.com/user/balance", key, null);
        LocalDate start = LocalDate.now(ZoneOffset.UTC).withDayOfMonth(1);
        String base;
        if (p.equals("openai")) {
            base = "https://api.openai.com/v1/organization/usage/completions?start_time="
                + start.atStartOfDay().toEpochSecond(ZoneOffset.UTC);
        } else if (p.equals("anthropic")) {
            base = "https://api.anthropic.com/v1/organizations/usage_report/messages?starting_at="
                + start + "T00:00:00Z";
        } else {
            throw new Problem("Unknown provider.");
        }
        base += "&bucket_width=1d&limit=31";
        JSONArray buckets = new JSONArray();
        String page = "";
        for (int step = 0; step < 10; step++) {
            JSONObject obj = request(base + page, key, null);
            JSONArray a = obj.getJSONArray("data");
            for (int i = 0; i < a.length(); i++) buckets.put(a.getJSONObject(i));
            if (!obj.optBoolean("has_more")) {
                return new JSONObject().put("data", buckets).put("month", start.toString());
            }
            page = "&page=" + URLEncoder.encode(obj.getString("next_page"), "UTF-8");
        }
        throw new Problem("Provider returned too many pages. Report was not saved.");
    }
}
