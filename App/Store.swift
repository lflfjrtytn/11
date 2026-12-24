import Foundation

/// Настройки из окна «Ваши условия», курс Нацбанка и расчёт для висящего окошка.
final class Store {
  static let shared = Store()
  private let d = UserDefaults.standard
  var set: [String: Any] {
    get { (d.string(forKey: "set")?.data(using: .utf8)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:] }
  }
  func save(_ json: String) { d.set(json, forKey: "set") }
  func num(_ k: String, _ v: Double) -> Double { (set[k] as? NSNumber)?.doubleValue ?? v }
  var rate: [String: Any] { d.dictionary(forKey: "rate") ?? ["cny": 68.88, "usd": 461.66, "eur": 493.19, "src": "Нацбанк РК, 24.12.2026"] }
  func r(_ k: String) -> Double { (rate[k] as? NSNumber)?.doubleValue ?? 1 }

  struct Way { let name: String; let total: Double; let ship: Double; let cart: Double; let days: String; let free: Bool }
  func ways(_ i: Item) -> [Way] {
    let own = num("own", 0), cny = own > 0 ? own : r("cny"), usd = r("usd"), eur = r("eur"), we = set["pay"] as? String == "we"
    let fee = num("fee", 3) / 100, e = i.price * cny / eur
    var duty = 0.0, imp = 0.0, dv = 0.0
    let c = Calendar(identifier: .gregorian).component(.year, from: Date())
    if c < 2027 { if e > 200 || i.kg > 31 { duty = max(0.15 * max(0, e - 200), 2 * max(0, i.kg - 31)) } }
    else if e > 200 { duty = max(0.05 * e, i.kg); imp = (e + duty) * 0.16; dv = duty * 0.16 }
    func way(_ n: String, _ vat: Bool, _ kgUsd: Double, _ we: Bool, _ days: String) -> Way {
      let g = i.price * cny * (we ? 1 : 1 + num("bank", 2) / 100), v = vat ? 1.16 : 1, f = we ? 1 : 1 + fee, s = i.kg * kgUsd * usd
      return Way(name: n, total: g * v * f + s + (duty + (vat ? dv : imp)) * eur, ship: s, cart: i.price * v * f, days: days, free: vat)
    }
    var w: [Way] = []
    if i.free && i.kg < 10 { w.append(way("Бесплатная доставка", true, 0, false, "11–20 рабочих дней")) }
    if i.kg > 0 {
      if num("cargo", 0) > 0 { let n = set["name"] as? String ?? ""; w.append(way(n.isEmpty ? "Моё карго" : n, false, num("cargo", 0), we, set["days"] as? String ?? "")) }
      w.append(way("Jańa Post", false, num("jana", 4.59), we, "12–20 дней"))
    }
    return w.sorted { $0.total < $1.total }
  }
  func bare(_ i: Item) -> Double { let own = num("own", 0); return i.price * (own > 0 ? own : r("cny")) * (1 + num("bank", 2) / 100) * (1 + num("fee", 3) / 100) }

  func refresh(_ done: @escaping () -> Void) {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "dd.MM.yyyy"
    let day = f.string(from: Date())
    guard d.string(forKey: "rateDay") != day, let u = URL(string: "https://nationalbank.kz/rss/get_rates.cfm?fdate=\(day)") else { return }
    URLSession.shared.dataTask(with: u) { data, _, _ in
      guard let x = data.flatMap({ String(data: $0, encoding: .utf8) }) else { return }
      func get(_ code: String) -> Double {
        for part in x.components(separatedBy: "<item>") where part.contains("<title>\(code)</title>") {
          if let m = match("<description>\\s*([\\d.]+)", part), let v = Double(m[1]) { return v / (match("<quant>\\s*(\\d+)", part).flatMap { Double($0[1]) } ?? 1) }
        }
        return 0
      }
      let c = get("CNY"), s = get("USD"), e = get("EUR")
      guard c > 30, c < 150, s > 200, s < 1000, e > 200, e < 1200 else { return }
      self.d.set(["cny": c, "usd": s, "eur": e, "src": "Нацбанк РК, \(day)"], forKey: "rate"); self.d.set(day, forKey: "rateDay")
      DispatchQueue.main.async(execute: done)
    }.resume()
  }
}
