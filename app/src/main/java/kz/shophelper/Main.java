package kz.shophelper;
import android.app.Activity;
import android.content.*;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.text.InputType;
import android.widget.*;

public class Main extends Activity {
  LinearLayout b; SharedPreferences p; TextView state;
  int dp(int v) { return Math.round(v * getResources().getDisplayMetrics().density); }
  TextView tv(String s, int size) { TextView t = new TextView(this); t.setText(s); t.setTextSize(size); t.setPadding(0, dp(12), 0, dp(4)); b.addView(t); return t; }
  void btn(String s, android.view.View.OnClickListener l) { Button x = new Button(this); x.setText(s); x.setAllCaps(false); x.setTextSize(16); x.setOnClickListener(l); b.addView(x); }

  @Override protected void onCreate(Bundle s) {
    super.onCreate(s); p = getSharedPreferences("s", MODE_PRIVATE);
    b = new LinearLayout(this); b.setOrientation(LinearLayout.VERTICAL); b.setPadding(dp(20), dp(12), dp(20), dp(40)); b.setFitsSystemWindows(true);
    ScrollView sc = new ScrollView(this); sc.addView(b); setContentView(sc);
    state = tv("", 22);
    tv("Нажмите кнопку, найдите в списке «Помощник покупок» и включите. Потом откройте Pinduoduo: посылка появится справа.", 16);
    btn("Включить помощника", v -> startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)));
    tv("Телефон не даёт включить? Откройте сведения о приложении, нажмите ⋮ вверху и «Разрешить ограниченные настройки», потом вернитесь сюда.", 16);
    btn("Сведения о приложении", v -> startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + getPackageName()))));
    tv("Чтение отзывов (по желанию)", 20);
    tv("Чтобы помощник переводил товар и пересказывал отзывы, нужен свой ключ Claude API. Он платный отдельно. С ключом при открытии окна текст и снимок карточки уходят в Anthropic. Экраны оплаты и адреса помощник старается не читать, но кнопку там лучше не нажимать.", 15);
    EditText key = new EditText(this); key.setHint("Ключ API"); key.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD); key.setText(p.getString("key", "")); b.addView(key);
    btn("Сохранить ключ", v -> { p.edit().putString("key", key.getText().toString().trim()).apply(); Toast.makeText(this, "Сохранено", Toast.LENGTH_SHORT).show(); });
  }
  @Override protected void onResume() {
    super.onResume();
    String on = Settings.Secure.getString(getContentResolver(), Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES);
    state.setText(on != null && on.contains(getPackageName() + "/") ? "Помощник включён" : "Помощник выключен");
  }
}
