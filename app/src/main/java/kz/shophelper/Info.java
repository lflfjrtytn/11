package kz.shophelper;
import java.util.*;
import java.util.regex.*;

/** Разбор текста с экрана, без Android и без интернета. */
final class Info {
  final List<Double> prices = new ArrayList<>();
  final List<String> good = new ArrayList<>(), bad = new ArrayList<>();
  double kg; boolean free, product, list, secret; String title = "";

  static Info read(String t) {
    Info r = new Info();
    Matcher m = Pattern.compile("[¥￥]\\s*(\\d+)\\s*(\\.\\s*\\d+)?").matcher(t);
    while (m.find() && r.prices.size() < 5) {
      double p = Double.parseDouble(m.group(1) + (m.group(2) == null ? "" : m.group(2).replaceAll("\\s", "")));
      if (p > 0 && !r.prices.contains(p)) r.prices.add(p);
    }
    // только рядом со словом «вес»: иначе за вес товара примем «на рост/вес человека 100斤»
    m = Pattern.compile("(?:重量|净重|毛重|净含量|[Ww]eight)\\D{0,8}(\\d+(?:\\.\\d+)?)\\s*(kg|KG|Kg|千克|公斤|斤|g|G|克)").matcher(t);
    if (m.find()) {
      double v = Double.parseDouble(m.group(1)); String u = m.group(2).toLowerCase(Locale.ROOT);
      r.kg = u.equals("斤") ? v / 2 : u.equals("g") || u.equals("克") ? v / 1000 : v;
    }
    // экран оплаты, адреса и документов не разбираем
    r.secret = Pattern.compile("提交订单|确认订单|身份证|银行卡号|支付密码|ИИН|(?i:submit order|place order|card number|id number)").matcher(t).find();
    r.list = r.prices.size() >= 5;
    r.product = !r.prices.isEmpty() && !r.secret && Pattern.compile("(?im)^\\s*(发起拼单|单独购买|立即购买|免拼购买|去拼单|直接拼成|buy now|buy alone|buy individually|start group( buy)?|купить( сейчас)?|начать групповую покупку)").matcher(t).find();
    // название: самая длинная строка, у иероглифов вес вдвое больше, служебные строки пропускаем
    int best = 0;
    for (String l : t.split("\n")) {
      l = l.trim();
      if (l.length() < 8 || l.length() > 160 || l.contains("http") || Pattern.compile("[¥￥]|(?i)shipping|deliver|refund|доставк|возврат|包邮|运费|退款|发货|已拼|评价").matcher(l).find()) continue;
      int w = 0; for (int i = 0; i < l.length(); i++) w += l.charAt(i) >= 0x4e00 && l.charAt(i) <= 0x9fff ? 2 : 1;
      if (w > best) { best = w; r.title = l; }
    }
    r.free = Pattern.compile("free\\s+shipping\\s+to\\s+kazakhstan|哈萨克斯坦\\s*(包邮|免邮)|KZ\\s*包邮|бесплатная доставка в казахстан", Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE).matcher(t).find();
    add(t, r.good, "旗舰店|(?i:flagship)", "Написано «флагманский магазин». Сверьте название с брендом");
    add(t, r.good, "假一赔十", "Продавец обещает 10-кратную компенсацию за подделку");
    add(t, r.good, "百亿补贴", "Товар из программы субсидий площадки");
    add(t, r.good, "7天无理由", "Возврат за 7 дней без причины (обычно только внутри Китая)");
    m = Pattern.compile("(\\d+)\\s*(?:年老店|年店|-?\\s*[Yy]r\\.? [Ss]tore)").matcher(t);
    if (m.find()) (Integer.parseInt(m.group(1)) >= 2 ? r.good : r.bad).add("Магазину, лет: " + m.group(1));
    m = Pattern.compile("已[拼售]\\s*([\\d.]+)\\s*(万?)\\+?\\s*件").matcher(t);
    if (m.find()) {
      double n = Double.parseDouble(m.group(1)) * (m.group(2).isEmpty() ? 1 : 10000);
      (n >= 1000 ? r.good : r.bad).add((n >= 1000 ? "Много покупок: " : "Мало покупок: ") + String.format(Locale.ROOT, "%.0f", n));
    }
    m = Pattern.compile("(?i)(?:store )?sales:?\\s*([\\d.]+)\\s*([km])?|([\\d.]+)\\s*([km])?\\+?\\s*sold").matcher(t);
    if (!t.contains("已拼") && !t.contains("已售") && m.find()) {
      boolean a = m.group(1) != null; String u = a ? m.group(2) : m.group(4);
      double n = Double.parseDouble((a ? m.group(1) : m.group(3)).replaceAll("\\.$", "")) * (u == null ? 1 : u.equalsIgnoreCase("k") ? 1000 : 1e6);
      (n >= 1000 ? r.good : r.bad).add((n >= 1000 ? "Много покупок: " : "Мало покупок: ") + String.format(Locale.ROOT, "%.0f", n));
    }
    add(t, r.bad, "定金|预售", "Предоплата или предзаказ: отправят не сразу");
    add(t, r.bad, "高仿|复刻|1:1", "Похоже на копию: продавец пишет «реплика» или «1:1»");
    add(t, r.bad, "二手|翻新", "Товар б/у или восстановленный");
    return r;
  }
  private static void add(String t, List<String> l, String re, String s) { if (Pattern.compile(re).matcher(t).find()) l.add(s); }
}
