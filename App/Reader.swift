import Foundation
import ImageIO
import Vision

struct Line { let text: String; let height: CGFloat }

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
  private var next = 1, away = 0

  static func recognize(_ jpg: Data) -> [Line] {
    guard let src = CGImageSourceCreateWithData(jpg as CFData, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return [] }
    return recognize(img)
  }
  static func recognize(_ img: CGImage) -> [Line] {
    let q = VNRecognizeTextRequest()
    q.recognitionLevel = .accurate; q.usesLanguageCorrection = false
    q.recognitionLanguages = ["zh-Hans", "en-US"]
    q.usesCPUOnly = true // в фоне видеоядро недоступно
    try? VNImageRequestHandler(cgImage: img).perform([q])
    return (q.results ?? []).compactMap { r in r.topCandidates(1).first.map { Line(text: $0.string.trimmingCharacters(in: .whitespaces), height: r.boundingBox.height) } }
      .filter { !$0.text.isEmpty && !$0.text.contains("₸") }
  }

  static func price(_ lines: [Line]) -> (Double, Int) {
    var best = (0.0, CGFloat(0)), n = 0
    for l in lines {
      guard let m = match("[¥￥]\\s*(\\d{1,6}(?:\\s?\\.\\s?\\d{1,2})?)", l.text), let v = Double(m[1].replacingOccurrences(of: " ", with: "")), v > 0 else { continue }
      n += 1
      if l.height > best.1 { best = (v, l.height) }
    }
    return (best.0, n)
  }
  static func kind(_ lines: [Line]) -> Screen {
    let t = lines.map(\.text).joined(separator: "\n"), n = price(lines).1
    if match("提交订单|确认订单|身份证|银行卡|支付密码|收货地址|submit order|place order|card number|id number|\\bCVV\\b", t) != nil { return .secret }
    if n > 0, match("(发起拼单|单独购买|立即购买|免拼|去拼单|直接拼成|buy now|buy alone|buy individually|start group)", t) != nil { return .product }
    return n >= 4 ? .list : .other
  }

  /// Возвращает true, если появился новый товар.
  @discardableResult func feed(_ lines: [Line]) -> Bool {
    switch Reader.kind(lines) {
    case .secret: item = nil; away = 0; return false
    case .list: away += 1; if away > 1 { item = nil }; return false
    case .other: if item != nil { add(lines) }; return false
    case .product:
      away = 0
      let p = Reader.price(lines).0
      let fresh = item == nil || (item!.price != p && !lines.contains { $0.text == item!.title })
      if fresh { item = Item(); item!.id = next; next += 1; item!.price = p }
      add(lines); return fresh
    }
  }
  private func add(_ new: [Line]) {
    guard var i = item else { return }
    for l in new where i.lines.count < 700 && !i.lines.contains(l.text) { i.lines.append(l.text) }
    let t = i.lines.joined(separator: "\n")
    i.free = match("free\\s*shipping\\s*to\\s*kaz|哈萨克斯坦\\s*[包免]邮|KZ\\s*包邮", t) != nil
    if let m = match("(?:重量|净重|毛重|净含量|weight)[^\\d\\n]{0,8}(\\d+(?:\\.\\d+)?)\\s*(kg|千克|公斤|斤|g|克)", t), let v = Double(m[1]) {
      let u = m[2].lowercased(); i.kg = u == "斤" ? v / 2 : u == "g" || u == "克" ? v / 1000 : v
    }
    if i.title.isEmpty {
      func w(_ s: String) -> Int { s.unicodeScalars.reduce(0) { $0 + ((0x4e00...0x9fff).contains($1.value) ? 2 : 1) } }
      i.title = i.lines.filter { $0.count > 7 && match("[¥￥]|shipping|deliver|refund|包邮|运费|退款|发货|已拼|评价|https?:", $0) == nil }.max { w($0) < w($1) } ?? ""
    }
    var good: [String] = [], bad: [String] = []
    if let m = match("(\\d+)\\s*(?:年老店|年店|-?\\s*yr\\.?\\s*store)", t), let y = Int(m[1]) { if y >= 2 { good.append("Магазину, лет: \(y)") } else { bad.append("Магазину всего \(y) год") } }
    if let m = match("已[拼售]\\s*([\\d.]+)\\s*(万)?", t) ?? match("sales:?\\s*([\\d.]+)\\s*([km])?", t) ?? match("([\\d.]+)\\s*([km])?\\+?\\s*sold", t), let v = Double(m[1]) {
      let n = Int(v * (["万": 10_000, "k": 1000, "m": 1_000_000][m[2].lowercased()] ?? 1))
      if n >= 1000 { good.append("Много покупок: \(money(Double(n)))") } else { bad.append("Мало покупок: \(n)") }
    }
    for (p, s) in [("旗舰店|flagship", "Написано «флагманский магазин», сверьте с брендом"), ("假一赔十", "Обещают 10-кратную компенсацию за подделку"), ("百亿补贴", "Участвует в программе субсидий"), ("退货包运费", "Возврат за счёт магазина, обычно внутри Китая")] where match(p, t) != nil { good.append(s) }
    for (p, s) in [("高仿|复刻|1[:：]1", "Похоже на копию: пишут «1:1» или «реплика»"), ("定金|预售|pre-?sale", "Предзаказ: отправят не сразу"), ("二手|翻新|refurbished", "Б/у или восстановленный")] where match(p, t) != nil { bad.append(s) }
    i.good = good; i.bad = bad; item = i
  }
}

func money(_ v: Double) -> String {
  let f = NumberFormatter(); f.numberStyle = .decimal; f.groupingSeparator = "\u{00a0}"; f.maximumFractionDigits = 0
  return f.string(from: NSNumber(value: v)) ?? "\(Int(v))"
}
