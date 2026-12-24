import Foundation
import ImageIO
import Vision

struct Line { let text: String; let height: CGFloat; var box = CGRect.zero }

/// Что удалось понять о товаре. Живёт только в памяти.
struct Item {
  var id = 0, price = 0.0, kg = 0.0, free = false, title = ""
  var good: [String] = [], bad: [String] = [], lines: [String] = []
  var copy: Bool { bad.contains { $0.contains("копию") } }
}

func match(_ p: String, _ s: String) -> [String]? {
  guard let r = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
  return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
}

final class Reader {
  enum Screen { case product, list, secret, other }
  private(set) var item: Item?
  private(set) var status = ""
  private var next = 1, away = 0

  static func recognize(_ jpg: Data) -> [Line] {
    guard let src = CGImageSourceCreateWithData(jpg as CFData, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return [] }
    return recognize(img)
  }
  /// Наше же окошко тоже попадает на снимок: свои надписи пропускаем.
  private static let own = "Жду товар|Откройте карт|Читаю экран|Перед оплатой и|с доставкой:|рабочих дн|Магазину|покупок:|Плохого не|Есть сомн|Проверьте маг|Пролистайте|Адрес: |В корзине около|При получении|платить не нужно|без доставки|нужен вес|Впишите вес|Лучше не брать|Похоже на копию|Возврат за сч|Написано «|Обещают 10|Участвует в|Предзаказ: |Вижу строк|Признаков пока"
  private static func pass(_ img: CGImage, _ langs: [String]) -> [Line] {
    let q = VNRecognizeTextRequest()
    q.recognitionLevel = .accurate; q.usesLanguageCorrection = false; q.recognitionLanguages = langs
    q.usesCPUOnly = true // в фоне видеоядро недоступно
    try? VNImageRequestHandler(cgImage: img).perform([q])
    return (q.results ?? []).compactMap { r in r.topCandidates(1).first.map { Line(text: $0.string.trimmingCharacters(in: .whitespaces), height: r.boundingBox.height, box: r.boundingBox) } }
  }
  static func recognize(_ img: CGImage) -> [Line] {
    // китайская модель не знает кириллицу, поэтому читаем дважды и русские строки берём из второго прохода
    let ru = pass(img, ["ru-RU", "en-US"]).filter { match("[а-яё]{3}", $0.text) != nil }
    let zh = pass(img, ["zh-Hans", "en-US"]).filter { l in !ru.contains { r in let i = r.box.intersection(l.box); return !i.isNull && i.width * i.height > 0.5 * l.box.width * l.box.height && match("[\\u4e00-\\u9fff]{2}|[¥￥]", l.text) == nil } }
    return (zh + ru).filter { !$0.text.isEmpty && !$0.text.contains("₸") && match(own, $0.text) == nil }
  }

  /// Все цены на экране с размером шрифта, самая крупная первой.
  static func prices(_ lines: [Line]) -> [(value: Double, height: CGFloat)] {
    lines.compactMap { l in
      guard let m = match("(?:[¥￥]|^[YＹ半羊])\\s*(\\d{1,6}(?:\\s?[.,]\\s?\\d{1,2})?)", l.text), let v = Double(m[1].replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")), v > 0 else { return nil }
      return (v, l.height)
    }.sorted { $0.height > $1.height }
  }
  static func price(_ lines: [Line]) -> Double {
    let p = prices(lines), top = p.first
    // значок ¥ мелкий, и крупная цифра иногда читается отдельно от него
    let hs = lines.map(\.height).sorted(), mid = hs.isEmpty ? 0 : hs[hs.count / 2]
    let big = lines.filter { $0.box.midY > 0.12 && $0.height > max(mid * 1.6, (top?.height ?? 0) * 1.25) && match("^\\d{1,6}([.,]\\d{1,2})?$", $0.text) != nil }.max { $0.height < $1.height }
    if let b = big, lines.contains(where: { match("[¥￥]", $0.text) != nil }), let v = Double(b.text.replacingOccurrences(of: ",", with: ".")), v > 0 { return v }
    return top?.value ?? 0
  }
  static func kind(_ lines: [Line]) -> Screen {
    let t = lines.map(\.text).joined(separator: "\n"), p = prices(lines), v = price(lines)
    if match("提交订单|确认订单|身份证|银行卡号|支付密码|submit order|place order|card number|id number|\\bCVV\\b|оформить заказ|подтвердить заказ|отправить заказ|номер карты|\\bИИН\\b|введите пароль", t) != nil { return .secret }
    guard v > 0 else { return .other }
    if match("发起拼单|单独购买|立即购买|免拼|直接拼成|buy now|buy alone|buy individually|start group|join group|купить|начать групп|групповая цена|создать групп|в одиночку|заказать сейчас", t) != nil { return .product }
    // лента и поиск: несколько цен одинаковым крупным шрифтом
    let peers = p.filter { $0.height > p[0].height * 0.78 }.count
    if p.count > 1 && peers > 1 { return .list }
    let hs = lines.map(\.height).sorted(), mid = hs[hs.count / 2]
    return (p.first?.height ?? 1) > mid * 1.25 ? .product : .other
  }

  /// Возвращает true, если появился новый товар.
  @discardableResult func feed(_ lines: [Line]) -> Bool {
    let kind = Reader.kind(lines)
    status = "Вижу строк: \(lines.count), цен: \(Reader.prices(lines).count)" + (kind == .secret ? ", экран оплаты не читаю" : kind == .list ? ", это список" : "")
    switch kind {
    case .secret: item = nil; away = 0; return false
    case .list: away += 1; if away > 1 { item = nil }; return false
    case .other: if item != nil { add(lines) }; return false
    case .product:
      away = 0
      let p = Reader.price(lines)
      let fresh = item == nil || (item!.price != p && !lines.contains { $0.text == item!.title })
      if fresh { item = Item(); item!.id = next; next += 1; item!.price = p }
      add(lines); return fresh
    }
  }
  private func add(_ new: [Line]) {
    guard var i = item else { return }
    for l in new where i.lines.count < 700 && !i.lines.contains(l.text) { i.lines.append(l.text) }
    let t = i.lines.joined(separator: "\n")
    i.free = match("free\\s*shipping\\s*to\\s*kaz|哈萨克斯坦\\s*[包免]邮|KZ\\s*包邮|бесплатн\\w* доставк\\w* в каз", t) != nil
    if let m = match("(?:重量|净重|毛重|净含量|weight|вес|масса)[^\\d\\n]{0,8}(\\d+(?:\\.\\d+)?)\\s*(kg|кг|千克|公斤|斤|g|г|克)", t), let v = Double(m[1]) {
      let u = m[2].lowercased(); i.kg = u == "斤" ? v / 2 : u == "g" || u == "г" || u == "克" ? v / 1000 : v
    }
    if i.title.isEmpty {
      func w(_ s: String) -> Int { s.unicodeScalars.reduce(0) { $0 + ((0x4e00...0x9fff).contains($1.value) ? 2 : (0x400...0x4ff).contains($1.value) ? 3 : 1) } }
      i.title = i.lines.filter { $0.count > 7 && match("[¥￥]|shipping|deliver|refund|包邮|运费|退款|发货|已拼|评价|https?:|доставк|возврат|продаж|продано|отзыв|магазин|купить|скидк", $0) == nil }.max { w($0) < w($1) } ?? ""
    }
    var good: [String] = [], bad: [String] = []
    if let m = match("(\\d+)\\s*(?:年老店|年店|-?\\s*yr\\.?\\s*store|[- ]?летн\\w+ магазин|(?:год|года|лет) (?:магазин|на рынке))", t), let y = Int(m[1]) { if y >= 2 { good.append("Магазину, лет: \(y)") } else { bad.append("Магазину всего \(y) год") } }
    if let m = match("已[拼售]\\s*([\\d.]+)\\s*(万)?", t) ?? match("sales:?\\s*([\\d.]+)\\s*([km])?", t) ?? match("([\\d.]+)\\s*([km])?\\+?\\s*sold", t) ?? match("(?:продаж|продано)[^\\d\\n]{0,14}([\\d.]+)\\s*([kmкм])?", t) ?? match("([\\d.]+)\\s*([kmкмт])?\\+?\\s*продан", t), let v = Double(m[1]) {
      let n = Int(v * (["万": 10_000, "k": 1000, "к": 1000, "т": 1000, "m": 1_000_000, "м": 1_000_000][m[2].lowercased()] ?? 1))
      if n >= 1000 { good.append("Много покупок: \(money(Double(n)))") } else { bad.append("Мало покупок: \(n)") }
    }
    for (p, s) in [("旗舰店|flagship|флагман", "Написано «флагманский магазин», сверьте с брендом"), ("假一赔十", "Обещают 10-кратную компенсацию за подделку"), ("百亿补贴", "Участвует в программе субсидий"), ("退货包运费|возврат\\w* бесплатн|бесплатный возврат", "Возврат за счёт магазина, обычно внутри Китая")] where match(p, t) != nil { good.append(s) }
    for (p, s) in [("高仿|复刻|1[:：]1|реплика", "Похоже на копию: пишут «1:1» или «реплика»"), ("定金|预售|pre-?sale", "Предзаказ: отправят не сразу"), ("二手|翻新|refurbished", "Б/у или восстановленный")] where match(p, t) != nil { bad.append(s) }
    i.good = good; i.bad = bad; item = i
  }
}

func money(_ v: Double) -> String {
  let f = NumberFormatter(); f.numberStyle = .decimal; f.groupingSeparator = "\u{00a0}"; f.maximumFractionDigits = 0
  return f.string(from: NSNumber(value: v)) ?? "\(Int(v))"
}
