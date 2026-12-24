package kz.shophelper;
import android.app.Activity;
import android.content.*;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.text.InputType;
import android.widget.*;

public class Main extends Activity {
  LinearLayout b; SharedPreferences p; TextView state;
  int dp(int v) { return Math.round(v * getResources().getDisplayMetrics().density); }
  TextView tv(String s, int size) { TextView t = new TextView(this); t.setText(s); t.setTextSize(size); t.setTextColor(0xFF1D1D1F); t.setLineSpacing(0, 1.1f); if (size > 18) t.setTypeface(Typeface.DEFAULT_BOLD); t.setPadding(0, dp(size > 18 ? 22 : 6), 0, dp(4)); b.addView(t); return t; }
  void btn(String s, boolean main, android.view.View.OnClickListener l) {
    Button x = new Button(this); x.setText(s); x.setAllCaps(false); x.setTextSize(17); x.setTypeface(Typeface.DEFAULT_BOLD); x.setStateListAnimator(null); x.setTextColor(main ? 0xFFFFFFFF : 0xFF1D1D1F);
    GradientDrawable d = new GradientDrawable(); d.setColor(main ? 0xFF1C7D52 : 0xFFF1F1EF); d.setCornerRadius(dp(16)); x.setBackground(d); x.setOnClickListener(l);
    LinearLayout.LayoutParams q = new LinearLayout.LayoutParams(-1, dp(54)); q.topMargin = dp(10); b.addView(x, q);
  }

  @Override protected void onCreate(Bundle s) {
    super.onCreate(s); p = getSharedPreferences("s", MODE_PRIVATE);
    b = new LinearLayout(this); b.setOrientation(LinearLayout.VERTICAL); b.setPadding(dp(20), dp(20), dp(20), dp(40));
    ScrollView sc = new ScrollView(this); sc.addView(b); sc.setBackgroundColor(0xFFFFFFFF); sc.setFitsSystemWindows(true); setContentView(sc);
    ImageView im = new ImageView(this); im.setImageResource(R.drawable.face_ok); b.addView(im, new LinearLayout.LayoutParams(dp(96), dp(96)));
    state = tv("", 28);
    tv("Нажмите кнопку, найдите в списке «Помощник покупок» и включите. Потом откройте Pinduoduo: посылка появится справа.", 16);
    btn("Включить помощника", true, v -> startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)));
    tv("Не даёт включить?", 20);
    tv("Откройте сведения о приложении, нажмите ⋮ вверху и «Разрешить ограниченные настройки», потом вернитесь сюда.", 16);
    btn("Сведения о приложении", false, v -> startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + getPackageName()))));
    tv("Чтение отзывов (по желанию)", 20);
    tv("Чтобы помощник переводил товар и пересказывал отзывы, нужен свой ключ Claude API. Он платный отдельно. С ключом при открытии окна текст и снимок карточки уходят в Anthropic. Экраны оплаты и адреса помощник старается не читать, но кнопку там лучше не нажимать.", 15);
    EditText key = new EditText(this); key.setHint("Ключ API"); key.setTextColor(0xFF1D1D1F); key.setHintTextColor(0xFF5C5C5F); key.setMinHeight(dp(52)); key.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD); key.setText(p.getString("key", "")); b.addView(key);
    btn("Сохранить ключ", false, v -> { p.edit().putString("key", key.getText().toString().trim()).apply(); Toast.makeText(this, "Сохранено", Toast.LENGTH_SHORT).show(); });
  }
  @Override protected void onResume() {
    super.onResume();
    String on = Settings.Secure.getString(getContentResolver(), Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES);
    state.setText(on != null && on.contains(getPackageName() + "/") ? "Помощник включён" : "Помощник выключен");
  }
}
