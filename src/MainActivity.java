package app.quotanest.meter;

import android.app.*;
import android.content.*;
import android.net.Uri;
import android.os.*;
import android.security.keystore.*;
import android.text.InputType;
import android.util.Base64;
import android.view.*;
import android.webkit.*;
import android.widget.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.*;
import java.util.concurrent.*;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;
import org.json.*;

public class MainActivity extends Activity {
    static final String ROOT="https://appassets.androidplatform.net/";
    static final String ALIAS="quotanest-v1";
    static final int B64=Base64.URL_SAFE|Base64.NO_WRAP|Base64.NO_PADDING;
    final ExecutorService pool=Executors.newFixedThreadPool(3);
    final Map<String,String> pending=new ConcurrentHashMap<>();
    SharedPreferences prefs;
    WebView web;
    boolean ready;
    volatile String pendingShare;
    @Override public void onCreate(Bundle state){
        super.onCreate(state);
        prefs=getSharedPreferences("usage",MODE_PRIVATE);
        captureShare(getIntent());
        web=new WebView(this);
        web.setSaveEnabled(false);
        web.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
        FrameLayout host=new FrameLayout(this);
        host.addView(web);
        if(Build.VERSION.SDK_INT>=35){
            host.setOnApplyWindowInsetsListener((v,insets)->{
                android.graphics.Insets s=insets.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout()|WindowInsets.Type.ime());
                v.setPadding(s.left,s.top,s.right,s.bottom);
                return WindowInsets.CONSUMED;
            });
        }
        WebSettings cfg=web.getSettings();
        cfg.setJavaScriptEnabled(true);
        cfg.setAllowFileAccess(false);
        cfg.setAllowContentAccess(false);
        cfg.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        cfg.setCacheMode(WebSettings.LOAD_NO_CACHE);
        // Intercept every resource. Only packaged assets are served.
        web.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){return true;}
            @Override public WebResourceResponse shouldInterceptRequest(WebView v,WebResourceRequest r){
                String url=r.getUrl().toString();
                if(url.startsWith(ROOT)){
                    String path=url.substring(ROOT.length());
                    if(path.matches("index\\.html|style\\.css|app\\.js|model\\.js|art\\.js")){
                        String type=path.endsWith(".js")?"application/javascript":path.endsWith(".css")?"text/css":"text/html";
                        try{return new WebResourceResponse(type,"UTF-8",getAssets().open(path));}
                        catch(IOException ignored){}
                    }
                }
                return new WebResourceResponse("text/plain","UTF-8",new ByteArrayInputStream(new byte[0]));
            }
            @Override public void onPageFinished(WebView v,String url){
                ready=true;
                String shared=pendingShare;
                if(shared!=null){pendingShare=null;deliverShare(shared);}
            }
        });
        web.addJavascriptInterface(new Bridge(),"Native");
        setContentView(host);
        web.loadUrl(ROOT+"index.html");
    }
    @Override protected void onNewIntent(Intent intent){
        super.onNewIntent(intent);
        setIntent(intent);
        captureShare(intent);
        if(ready && pendingShare!=null){
            String shared=pendingShare;pendingShare=null;
            deliverShare(shared);
        }
    }
    void captureShare(Intent intent){
        if(intent==null||!Intent.ACTION_SEND.equals(intent.getAction()))return;
        CharSequence seq=intent.getCharSequenceExtra(Intent.EXTRA_TEXT);
        if(seq==null)return;
        String text=seq.toString().trim();
        if(text.isEmpty())return;
        if(text.length()>20000)text=text.substring(0,20000);
        pendingShare=text;
    }
    void deliverShare(String text){
        String script="window.onSharedText && onSharedText("+JSONObject.quote(text)+")";
        runOnUiThread(()->{if(!isFinishing()&&!isDestroyed())web.evaluateJavascript(script,null);});
    }
    @Override protected void onResume(){
        super.onResume();
        if(ready)web.evaluateJavascript("window.resumeApp && resumeApp()",null);
    }
    @Override public void onBackPressed(){
        if(!ready){finish();return;}
        web.evaluateJavascript("window.goBack && goBack()",v->{if(!"true".equals(v))moveTaskToBack(true);});
    }
    @Override protected void onDestroy(){pool.shutdownNow();web.destroy();super.onDestroy();}
    void browser(String url){
        if(url==null)return;
        try {startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(url)));}
        catch(ActivityNotFoundException e){Toast.makeText(this,"No web browser installed",Toast.LENGTH_LONG).show();}
    }
    synchronized SecretKey master() throws Exception {
        KeyStore ks=KeyStore.getInstance("AndroidKeyStore");ks.load(null);
        if(ks.containsAlias(ALIAS))return (SecretKey)ks.getKey(ALIAS,null);
        KeyGenerator kg=KeyGenerator.getInstance("AES","AndroidKeyStore");
        kg.init(new KeyGenParameterSpec.Builder(ALIAS,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT)
            .setKeySize(256).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build());
        return kg.generateKey();
    }
    String seal(String tag,String value) throws Exception {
        Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.ENCRYPT_MODE,master());
        cipher.updateAAD(tag.getBytes(StandardCharsets.UTF_8));
        return Base64.encodeToString(cipher.getIV(),B64)+"."+Base64.encodeToString(cipher.doFinal(value.getBytes(StandardCharsets.UTF_8)),B64);
    }
    String unlock(String tag) throws Exception {
        String[] parts=prefs.getString(tag,"").split("\\.");
        Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");
        cipher.init(Cipher.DECRYPT_MODE,master(),new GCMParameterSpec(128,Base64.decode(parts[0],B64)));
        cipher.updateAAD(tag.getBytes(StandardCharsets.UTF_8));
        return new String(cipher.doFinal(Base64.decode(parts[1],B64)),StandardCharsets.UTF_8);
    }
    static boolean valid(String id){return id!=null && id.matches("[a-z0-9]{6,42}");}
    public final class Bridge {
        @JavascriptInterface public String load(){return prefs.getString("state","");}
        @JavascriptInterface public boolean save(String json){
            return json.length()<2000000 && prefs.edit().putString("state",json).commit();
        }
        @JavascriptInterface public void open(String p){runOnUiThread(()->browser(Provider.dashboard(p)));}
        @JavascriptInterface public String readClipboard(){
            final String[] result={""};
            CountDownLatch latch=new CountDownLatch(1);
            runOnUiThread(()->{
                try{
                    ClipboardManager cm=(ClipboardManager)getSystemService(CLIPBOARD_SERVICE);
                    if(cm!=null && cm.hasPrimaryClip()){
                        ClipData clip=cm.getPrimaryClip();
                        if(clip!=null && clip.getItemCount()>0){
                            CharSequence cs=clip.getItemAt(0).coerceToText(MainActivity.this);
                            if(cs!=null){
                                String s=cs.toString();
                                result[0]=s.length()>20000?s.substring(0,20000):s;
                            }
                        }
                    }
                }catch(Exception ignored){}
                finally{latch.countDown();}
            });
            try{latch.await(600,TimeUnit.MILLISECONDS);}catch(InterruptedException ignored){}
            return result[0];
        }
        @JavascriptInterface public void connect(String id,String p,boolean oauth){
            if(!valid(id)||oauth&&!p.equals("router"))return;
            runOnUiThread(()->prompt(id,p,oauth));
        }
        @JavascriptInterface public void connectFeed(String id,String url,boolean withToken){
            if(!valid(id))return;
            try{Provider.validateFeedUrl(url);}
            catch(Provider.Problem e){respond(id,null,e.getMessage());return;}
            if(withToken)runOnUiThread(()->promptFeedToken(id,url.trim()));
            else fetchFeed(id,url.trim(),null,false);
        }
        @JavascriptInterface public boolean accept(String id,String p){
            String tag=p+"_"+id;
            String sealed=pending.remove(tag);
            return sealed!=null && prefs.edit().putString(tag,sealed).commit();
        }
        @JavascriptInterface public boolean acceptFeed(String id,boolean hasToken){
            if(!valid(id))return false;
            String tag="feed_"+id;
            if(!hasToken){
                pending.remove(tag);
                return prefs.edit().remove(tag).commit();
            }
            String sealed=pending.remove(tag);
            return sealed!=null && prefs.edit().putString(tag,sealed).commit();
        }
        @JavascriptInterface public void forget(String id,String p){
            if(!valid(id))return;
            pending.remove(p+"_"+id);
            pending.remove("feed_"+id);
            prefs.edit().remove(p+"_"+id).remove("feed_"+id).commit();
        }
        @JavascriptInterface public void limits(String id,String p,String project){
            if(!valid(id)||!("openai".equals(p)||"anthropic".equals(p)))return;
            pool.execute(()->{
                String raw="",error="";
                try {raw=Provider.limits(p,unlock(p+"_"+id),project).toString();}
                catch(Provider.Problem e){error=e.getMessage();}
                catch(Exception e){error="Could not load rate limits. Check your connection and permissions.";}
                String js="rateResult("+JSONObject.quote(id)+","+JSONObject.quote(project)+","+JSONObject.quote(raw)+","+JSONObject.quote(error)+")";
                runOnUiThread(()->{if(!isFinishing()&&!isDestroyed())web.evaluateJavascript(js,null);});
            });
        }
        @JavascriptInterface public void sync(String id,String p){
            if(valid(id))fetch(id,p,null,null);
        }
        @JavascriptInterface public void syncFeed(String id,String url,boolean hasToken){
            if(valid(id))fetchFeed(id,url,null,hasToken);
        }
    }
    void promptFeedToken(String id,String url){
        EditText input=new EditText(this);
        input.setSingleLine(true);
        input.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
        input.setInputType(InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_PASSWORD);
        input.setHint("Bearer token");
        FrameLayout box=new FrameLayout(this);int pad=(int)(getResources().getDisplayMetrics().density*20);
        box.setPadding(pad,0,pad,0);box.addView(input);
        AlertDialog dialog=new AlertDialog.Builder(this).setTitle("Auto-sync token")
            .setMessage("The Bearer token will be encrypted with Android Keystore and sent only to your selected HTTPS endpoint.")
            .setView(box).setPositiveButton("Connect",null)
            .setNegativeButton("Cancel",(d,i)->respond(id,null,"cancel"))
            .setOnCancelListener(d->respond(id,null,"cancel")).create();
        dialog.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        dialog.show();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v->{
            String val=input.getText().toString().trim();
            if(!val.matches("[!-~]{4,2048}")){input.setError("Paste a valid token without spaces.");return;}
            input.setText("");dialog.dismiss();fetchFeed(id,url,val,true);
        });
    }
    void prompt(String id,String p,boolean oauth) {
        String name;
        try{name=Provider.title(p);}catch(Exception e){return;}
        boolean admin=p.equals("openai")||p.equals("anthropic");
        String verifier;
        if(oauth){
            try{
                byte[] random=new byte[32];new SecureRandom().nextBytes(random);
                verifier=Base64.encodeToString(random,B64);
                String challenge=Base64.encodeToString(MessageDigest.getInstance("SHA-256").digest(verifier.getBytes(StandardCharsets.US_ASCII)),B64);
                browser("https://openrouter.ai/auth?code_challenge="+challenge+"&code_challenge_method=S256&key_label=QuotaNest&limit=1");
            }catch(Exception e){respond(id,null,"Could not start sign-in.");return;}
        }else verifier=null;
        EditText input=new EditText(this);
        input.setSingleLine(true);
        input.setImportantForAutofill(View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS);
        input.setInputType(InputType.TYPE_CLASS_TEXT|InputType.TYPE_TEXT_VARIATION_PASSWORD);
        input.setHint(oauth?"One-time code":admin?"Organization admin key":"API key");
        FrameLayout box=new FrameLayout(this);int pad=(int)(getResources().getDisplayMetrics().density*20);
        box.setPadding(pad,0,pad,0);box.addView(input);
        AlertDialog dialog=new AlertDialog.Builder(this).setTitle(name)
            .setMessage(oauth?"After signing in, paste the code from OpenRouter within 10 minutes. This creates a new key.":(admin?"Admin keys grant broad access. Use only on a trusted device. ":"")+"The key will be encrypted on this phone and sent only to "+name+".")
            .setView(box).setPositiveButton("Connect",null)
            .setNegativeButton("Cancel",(d,i)->respond(id,null,"cancel"))
            .setOnCancelListener(d->respond(id,null,"cancel")).create();
        dialog.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        dialog.show();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v->{
            String val=input.getText().toString().trim();
            if(!val.matches("[!-~]{6,2048}")){input.setError("Paste a complete value without spaces.");return;}
            if(!oauth && (val.startsWith("sk-ant-")&&!p.equals("anthropic") || val.startsWith("sk-or-")&&!p.equals("router") || val.startsWith("sk-admin-")&&!p.equals("openai"))){
                input.setError("This looks like a key from another provider.");return;
            }
            input.setText("");dialog.dismiss();fetch(id,p,val,verifier);
        });
    }
    void fetch(String id,String p,String value,String verifier){
        pool.execute(()->{
            String tag=p+"_"+id;
            try{
                String key=value==null?unlock(tag):verifier==null?value:Provider.exchange(value,verifier);
                JSONObject report=Provider.report(p,key);
                if(value!=null)pending.put(tag,seal(tag,key));
                respond(id,report,"");
            }catch(Provider.Problem e){respond(id,null,e.getMessage());}
            catch(IOException e){respond(id,null,"Cannot reach the provider. Check your connection and retry.");}
            catch(JSONException e){respond(id,null,"Unexpected provider report. Please retry later.");}
            catch(Exception e){respond(id,null,"Could not access the protected key. Reconnect this account.");}
        });
    }
    void fetchFeed(String id,String url,String newToken,boolean hasToken){
        pool.execute(()->{
            String tag="feed_"+id;
            try{
                String token=newToken!=null?newToken:(hasToken?unlock(tag):null);
                JSONObject report=Provider.fetchFeed(url,token);
                if(newToken!=null)pending.put(tag,seal(tag,newToken));
                respond(id,report,"");
            }catch(Provider.Problem e){respond(id,null,e.getMessage());}
            catch(IOException e){respond(id,null,"Cannot reach the auto-sync endpoint. Check the URL and connection.");}
            catch(JSONException e){respond(id,null,"Endpoint did not return valid JSON. Check the response format.");}
            catch(Exception e){respond(id,null,"Could not access the saved token. Reconnect this tracker.");}
        });
    }
    void respond(String id,JSONObject report,String err){
        String script="received("+JSONObject.quote(id)+","+(report==null?"null":JSONObject.quote(report.toString()))+","+JSONObject.quote(err)+")";
        runOnUiThread(()->{if(!isFinishing()&&!isDestroyed())web.evaluateJavascript(script,null);});
    }
}
