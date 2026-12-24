package kz.shophelper;
import android.accessibilityservice.AccessibilityService;
import android.content.*;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.*;
import android.text.TextUtils;
import android.util.Base64;
import android.util.Log;
import android.view.*;
import android.view.accessibility.*;
import android.webkit.*;
import android.widget.*;
import java.io.ByteArrayOutputStream;
import java.util.*;
import org.json.*;

public class Svc extends AccessibilityService {
  static final String TAG = "ShopHelper", PDD = "com.xunmeng.pinduoduo";
  final Handler ui = new Handler(Looper.getMainLooper());
  WindowManager wm; SharedPreferences p;
  LinearLayout bubble; ImageView dot; TextView chip; WindowManager.LayoutParams bp, wp;
  WebView web; boolean open, ready, awake, waiting;
  final LinkedHashSet<String> seen = new LinkedHashSet<>(); // текст одного товара, только в памяти
  Info info; int id = 0, miss = 0; double lastPrice; String shot;

  @Override protected void onServiceConnected() {
    wm = (WindowManager) getSystemService(WINDOW_SERVICE);
    p = getSharedPreferences("s", MODE_PRIVATE);
    new Thread(() -> Net.rates(p)).start();
    check.run();
  }
  @Override public void onAccessibilityEvent(AccessibilityEvent e) {
    if (e.getEventType() == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED && !PDD.contentEquals(e.getPackageName() == null ? "" : e.getPackageName())) return;
    if (!waiting) { waiting = true; ui.postDelayed(check, 500); }
  }
  @Override public void onInterrupt() { }
  @Override public void onDestroy() {
    ui.removeCallbacksAndMessages(null); hide();
    if (bubble != null) wm.removeView(bubble);
    if (web != null) web.destroy();
    super.onDestroy();
  }
  int dp(float v) { return Math.round(v * getResources().getDisplayMetrics().density); }
  boolean night() { return (getResources().getConfiguration().uiMode & 48) == 32; }

  /** Окна Pinduoduo. У остальных приложений сверяем только имя, текст не читаем. */
  List<AccessibilityNodeInfo> roots() {
    List<AccessibilityNodeInfo> l = new ArrayList<>();
    for (AccessibilityWindowInfo w : getWindows()) {
      if (w.getType() != AccessibilityWindowInfo.TYPE_APPLICATION) continue;
      AccessibilityNodeInfo r = w.getRoot();
      if (r != null && r.getPackageName() != null && PDD.contentEquals(r.getPackageName())) l.add(r);
    }
    return l;
  }
  Runnable self() { return check; }
  /** На экране другое приложение? Смотрим только имя пакета. */
  boolean otherApp() {
    for (AccessibilityWindowInfo w : getWindows()) {
      AccessibilityNodeInfo r = w.getType() == AccessibilityWindowInfo.TYPE_APPLICATION ? w.getRoot() : null;
      if (r != null && r.getPackageName() != null && !PDD.contentEquals(r.getPackageName())) return true;
    }
    return false;
  }
  void collect(AccessibilityNodeInfo n, Set<String> out, int depth) {
    if (n == null || depth > 60 || out.size() > 500) return;
    if (n.isVisibleToUser() && !n.isPassword() && !n.isEditable()) {
      CharSequence t = TextUtils.isEmpty(n.getText()) ? n.getContentDescription() : n.getText();
      if (!TextUtils.isEmpty(t)) out.add(t.toString().trim());
    }
    for (int i = 0; i < n.getChildCount(); i++) collect(n.getChild(i), out, depth + 1);
  }

  final Runnable check = () -> {
    waiting = false;
    List<AccessibilityNodeInfo> r = roots();
    if (r.isEmpty()) {
      // при смене окон система на миг отдаёт пустой список: прячемся, только если Pinduoduo точно нет
      boolean other = otherApp();
      Log.i(TAG, "no shop: other=" + other + " miss=" + miss + " open=" + open);
      if (!other && miss++ < (open ? 1000 : 4)) { waiting = true; ui.postDelayed(self(), 500); return; }
      miss = 0; hide(); sleep(); if (bubble != null) bubble.setVisibility(View.GONE); return; }
    miss = 0;
    if (bubble == null) makeBubble();
    if (open) return;
    bubble.setVisibility(View.VISIBLE);
    read(r, false);
  };
  /** Копит текст, пока листают один товар; новый товар начинает заново. */
  void read(List<AccessibilityNodeInfo> r, boolean tapped) {
    Set<String> now = new LinkedHashSet<>();
    for (AccessibilityNodeInfo n : r) collect(n, now, 0);
    Info i = Info.read(TextUtils.join("\n", now));
    if (i.secret) { fresh(); info = i; sleep(); return; }
    if (i.product) {
      double price = i.prices.get(0);
      if (!awake || (price != lastPrice && !i.title.isEmpty() && !seen.contains(i.title))) { fresh(); lastPrice = price; }
    } else if (i.list && !tapped) { fresh(); info = i; sleep(); return; }
    if (seen.size() < 900) seen.addAll(now);
    Info all = Info.read(TextUtils.join("\n", seen));
    all.product = i.product || awake || (tapped && !i.prices.isEmpty() && !i.list);
    info = all;
    if (i.product && !awake) wake();
  }
  void fresh() { seen.clear(); id++; shot = null; awake = false; }

  JSONObject set() { try { return new JSONObject(p.getString("set", "{}")); } catch (JSONException e) { return new JSONObject(); } }
  void wake() {
    awake = true;
    JSONObject s = set(); double own = s.optDouble("own", 0);
    double t = Calc.best(info.prices.get(0), info.kg, info.free, own > 0 ? own : p.getFloat("cny", 68.88f), p.getFloat("usd", 461.66f),
      s.optDouble("cargo", 0), s.optDouble("jana", 4.59), s.optDouble("fee", 3), s.optDouble("bank", 2), "we".equals(s.optString("pay")));
    boolean copy = false; for (String b : info.bad) if (b.contains("копию")) copy = true;
    String m = copy ? "bad" : info.bad.isEmpty() && info.good.size() > 1 ? "ok" : "mid";
    look(m, 54);
    chip.setText((t > 0 ? String.format(new Locale("ru"), "%,d ₸", Math.round(t)) : "Товар вижу") + (copy ? "\nПохоже на копию" : t > 0 ? "\nс доставкой" : "\nНажмите, посчитаю"));
    chip.setVisibility(View.VISIBLE); ui.removeCallbacks(noChip); ui.postDelayed(noChip, 5000);
  }
  final Runnable noChip = () -> { if (chip != null) chip.setVisibility(View.GONE); };
  void sleep() { awake = false; if (bubble != null) { look("z", 44); noChip.run(); } }
  void look(String m, int size) {
    int c = m.equals("ok") ? 0xFF1C7D52 : m.equals("bad") ? 0xFFB83A2A : m.equals("mid") ? 0xFF9A6410 : 0x33000000;
    GradientDrawable d = new GradientDrawable(); d.setShape(GradientDrawable.OVAL); d.setColor(Color.WHITE); d.setStroke(dp(m.equals("z") ? 1 : 3), c);
    dot.setBackground(d); dot.setAlpha(m.equals("z") ? .75f : 1f);
    dot.setImageResource(m.equals("ok") ? R.drawable.face_ok : m.equals("bad") ? R.drawable.face_bad : m.equals("mid") ? R.drawable.face_mid : R.drawable.face_z);
    int q = dp(size / 6f); dot.setPadding(q, q, q, q);
    dot.setLayoutParams(new LinearLayout.LayoutParams(dp(size), dp(size)));
    GradientDrawable h = new GradientDrawable(); h.setColor(c); h.setCornerRadius(dp(16)); chip.setBackground(h);
  }

  WindowManager.LayoutParams lp(int w, int h, int flags) {
    return new WindowManager.LayoutParams(w, h, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, flags | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED, PixelFormat.TRANSLUCENT);
  }
  void makeBubble() {
    bubble = new LinearLayout(this); bubble.setGravity(Gravity.CENTER_VERTICAL);
    chip = new TextView(this); chip.setTextColor(Color.WHITE); chip.setTextSize(15); chip.setTypeface(Typeface.DEFAULT_BOLD); chip.setPadding(dp(14), dp(7), dp(14), dp(7)); chip.setVisibility(View.GONE);
    LinearLayout.LayoutParams m = new LinearLayout.LayoutParams(-2, -2); m.rightMargin = dp(8); bubble.addView(chip, m);
    dot = new ImageView(this); dot.setContentDescription("Помощник покупок"); bubble.addView(dot); look("z", 44);
    bp = lp(-2, -2, WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE);
    bp.gravity = Gravity.TOP | Gravity.END; bp.x = p.getInt("bx", dp(10)); bp.y = p.getInt("by", dp(420));
    View.OnTouchListener drag = new View.OnTouchListener() {
      float sx, sy; int ox, oy; boolean moved;
      public boolean onTouch(View v, MotionEvent e) {
        float dx = e.getRawX() - sx, dy = e.getRawY() - sy;
        switch (e.getActionMasked()) {
          case MotionEvent.ACTION_DOWN: sx = e.getRawX(); sy = e.getRawY(); ox = bp.x; oy = bp.y; moved = false; break;
          case MotionEvent.ACTION_MOVE:
            if (Math.hypot(dx, dy) > dp(8)) moved = true;
            if (moved) { bp.x = Math.max(0, ox - (int) dx); bp.y = Math.max(0, oy + (int) dy); wm.updateViewLayout(bubble, bp); } break;
          case MotionEvent.ACTION_UP: if (moved) p.edit().putInt("bx", bp.x).putInt("by", bp.y).apply(); else v.performClick(); break;
        }
        return true;
      }
    };
    for (View v : new View[]{dot, chip}) { v.setOnTouchListener(drag); v.setOnClickListener(x -> tap()); }
    wm.addView(bubble, bp);
  }

  void tap() {
    Log.i(TAG, "tap open=" + open);
    if (open) return;
    read(roots(), true);
    if (info != null && info.secret) { Toast.makeText(this, "Экраны оплаты и адреса я не читаю", Toast.LENGTH_LONG).show(); return; }
    bubble.setVisibility(View.GONE);
    if (Build.VERSION.SDK_INT >= 30 && !p.getString("key", "").isEmpty() && info != null && info.product) ui.postDelayed(this::snap, 150); else show();
  }
  @android.annotation.TargetApi(30) void snap() {
    if (roots().isEmpty()) return;
    takeScreenshot(Display.DEFAULT_DISPLAY, getMainExecutor(), new TakeScreenshotCallback() {
      public void onSuccess(ScreenshotResult r) {
        try {
          Bitmap b = Bitmap.wrapHardwareBuffer(r.getHardwareBuffer(), r.getColorSpace()).copy(Bitmap.Config.ARGB_8888, false); r.getHardwareBuffer().close();
          float k = Math.min(1f, 1400f / Math.max(b.getWidth(), b.getHeight()));
          b = Bitmap.createScaledBitmap(b, Math.round(b.getWidth() * k), Math.round(b.getHeight() * k), true);
          ByteArrayOutputStream o = new ByteArrayOutputStream(); b.compress(Bitmap.CompressFormat.JPEG, 80, o);
          shot = Base64.encodeToString(o.toByteArray(), Base64.NO_WRAP);
        } catch (Exception ignored) { }
        show();
      }
      public void onFailure(int code) { show(); }
    });
  }

  int maxH() { return (int) (getResources().getDisplayMetrics().heightPixels * .8); }
  @android.annotation.SuppressLint({"SetJavaScriptEnabled", "AddJavascriptInterface"})
  void show() {
    if (open) return;
    open = true; Log.i(TAG, "show");
    if (web == null) {
      web = new WebView(this) {
        @Override public boolean dispatchKeyEvent(KeyEvent e) {
          if (e.getKeyCode() == KeyEvent.KEYCODE_BACK) { if (e.getAction() == KeyEvent.ACTION_UP) shut(); return true; }
          return super.dispatchKeyEvent(e);
        }
      };
      web.setBackgroundColor(Color.TRANSPARENT);
      web.getSettings().setJavaScriptEnabled(true); web.getSettings().setBlockNetworkLoads(true); web.getSettings().setTextZoom(100);
      web.addJavascriptInterface(new Bridge(), "App");
      web.setWebViewClient(new WebViewClient() {
        @Override public void onPageFinished(WebView v, String u) { Log.i(TAG, "page ready"); ready = true; load(); }
        @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return true; }
      });
      web.loadUrl("file:///android_asset/panel.html");
    }
    wp = lp(-1, maxH(), WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL);
    wp.gravity = Gravity.BOTTOM; wp.softInputMode = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE;
    wm.addView(web, wp);
    if (ready) load();
    new Thread(() -> Net.rates(p)).start();
  }
  void load() {
    if (!open) return;
    try {
      Info i = info == null ? Info.read("") : info;
      JSONObject d = new JSONObject().put("id", id).put("product", i.product).put("prices", new JSONArray(i.prices)).put("kg", i.kg).put("free", i.free).put("title", i.title)
        .put("good", new JSONArray(i.good)).put("bad", new JSONArray(i.bad)).put("key", !p.getString("key", "").isEmpty());
      JSONObject c = new JSONObject().put("cny", p.getFloat("cny", 68.88f)).put("usd", p.getFloat("usd", 461.66f)).put("eur", p.getFloat("eur", 493.19f))
        .put("src", p.getString("rateDay", "").isEmpty() ? "Нацбанк РК, 24.12.2026" : p.getString("rateSrc", "") + ", " + p.getString("rateDay", ""));
      js("load(" + d + "," + set() + "," + c + "," + Math.round(maxH() / getResources().getDisplayMetrics().density - 16) + ")");
    } catch (JSONException e) { Log.e("ShopHelper", "load", e); }
  }
  void js(String s) { web.evaluateJavascript(s.replace("\u2028", " ").replace("\u2029", " "), null); }
  void hide() { if (open) { open = false; wm.removeView(web); } }
  void shut() { hide(); shot = null; check.run(); }

  final class Bridge {
    @JavascriptInterface public void close() { ui.post(Svc.this::shut); }
    @JavascriptInterface public void save(String s) { p.edit().putString("set", s).apply(); }
    @JavascriptInterface public void height(double css) { ui.post(() -> {
      if (!open) return; int h = Math.min(maxH(), (int) Math.ceil(css * getResources().getDisplayMetrics().density));
      if (h > dp(80) && h != wp.height) { wp.height = h; wm.updateViewLayout(web, wp); } }); }
    @JavascriptInterface public void open(String u) { if (u.startsWith("https://")) ui.post(() -> go(new Intent(Intent.ACTION_VIEW, Uri.parse(u)), "Не нашёл браузер")); }
    @JavascriptInterface public void app() { ui.post(() -> go(new Intent(Svc.this, Main.class), "")); }
    @JavascriptInterface public void translate() { ui.post(() -> { String t = TextUtils.join("\n", seen);
      go(new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, t.substring(0, Math.min(4500, t.length()))).setPackage("com.google.android.apps.translate"), "Установите Google Переводчик"); }); }
    @JavascriptInterface public void ask() { ui.post(() -> { final int me = id; final String t = TextUtils.join("\n", seen), s = shot, k = p.getString("key", "");
      new Thread(() -> { String r = "null", e = null;
        try { r = Net.ai(k, t, s).toString(); } catch (java.net.UnknownHostException x) { e = "Нет интернета"; } catch (Exception x) { e = String.valueOf(x.getMessage()); }
        final String out = "answer(" + me + "," + r + "," + (e == null ? "null" : JSONObject.quote(e)) + ")"; ui.post(() -> { if (web != null) js(out); });
      }).start(); }); }
  }
  void go(Intent i, String err) { try { startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); hide(); } catch (ActivityNotFoundException e) { Toast.makeText(this, err, Toast.LENGTH_LONG).show(); } }
}
