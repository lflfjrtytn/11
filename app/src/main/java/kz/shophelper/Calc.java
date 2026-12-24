package kz.shophelper;

/** Сумма для подписи у кнопки. Полный расчёт с пошлиной живёт в assets/panel.html. */
final class Calc {
  /** Самый дешёвый способ в тенге или 0, если не хватает данных. */
  static double best(double price, double kg, boolean free, double cny, double usd, double cargo, double jana, double fee, double bank, boolean wechat) {
    if (price <= 0) return 0;
    double g = price * cny * (1 + bank / 100), f = 1 + fee / 100, r = 0;
    double base = wechat ? price * cny : g * f;
    if (free && kg < 10) r = g * 1.16 * f;
    if (kg > 0) {
      double w = base + kg * jana * usd; if (r == 0 || w < r) r = w;
      if (cargo > 0) { w = base + kg * cargo * usd; if (w < r) r = w; }
    }
    return r;
  }
}
