package kz.fakeshop;
/** Заглушка только для автопроверки: экран с текстом, похожим на карточку товара. Никому не раздаётся. */
public class Card extends android.app.Activity {
  @Override protected void onCreate(android.os.Bundle s) {
    super.onCreate(s);
    android.widget.LinearLayout b = new android.widget.LinearLayout(this); b.setOrientation(1); b.setPadding(40, 160, 40, 40);
    for (String t : new String[]{"¥", "129", "Free Shipping to Kazakhstan", "加厚羽绒服男士冬季连帽短款外套保暖", "已拼2.3万件", "6年老店", "退货包运费", "重量: 900g", "发起拼单"}) {
      android.widget.TextView v = new android.widget.TextView(this); v.setText(t); v.setTextSize(20); b.addView(v);
    }
    setContentView(b);
  }
}
