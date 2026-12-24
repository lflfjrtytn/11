import AVKit
import UIKit

/// Висящее окошко: системная «картинка в картинке», в которую рисуем карточку.
/// Кнопки перемотки в окошке листают страницы: цена, магазин, как заказать.
final class Floating: NSObject, AVPictureInPictureSampleBufferPlaybackDelegate, AVPictureInPictureControllerDelegate {
  static let size = CGSize(width: 720, height: 405)
  let view = UIView()
  let layer = AVSampleBufferDisplayLayer()
  var item: Item? { didSet { if item?.id != oldValue?.id { page = 0 }; draw() } }
  var status = ""
  var running = false { didSet { draw() } }
  private(set) var page = 0
  private var pip: AVPictureInPictureController?
  private var silence: AVAudioPlayer?, timer: Timer?

  override init() {
    super.init()
    layer.videoGravity = .resizeAspect; layer.cornerRadius = 22; layer.masksToBounds = true
    view.layer.addSublayer(layer)
    var tb: CMTimebase?
    CMTimebaseCreateWithSourceClock(allocator: nil, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &tb)
    if let tb = tb { CMTimebaseSetTime(tb, time: CMTime(value: 1800, timescale: 1)); CMTimebaseSetRate(tb, rate: 1); layer.controlTimebase = tb }
    if AVPictureInPictureController.isPictureInPictureSupported() {
      let c = AVPictureInPictureController(contentSource: .init(sampleBufferDisplayLayer: layer, playbackDelegate: self))
      c.canStartPictureInPictureAutomaticallyFromInline = true; c.delegate = self; pip = c
    }
    timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.draw() }
    awake(); draw()
  }
  /// Тихая звуковая дорожка не даёт системе усыпить приложение, пока висит окошко. Чужую музыку не прерывает.
  func awake() {
    let s = AVAudioSession.sharedInstance()
    try? s.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers]); try? s.setActive(true)
    if silence == nil {
      let n = 16000
      var w = Data("RIFF".utf8)
      func u32(_ v: Int) { var x = UInt32(v).littleEndian; w.append(Data(bytes: &x, count: 4)) }
      func u16(_ v: Int) { var x = UInt16(v).littleEndian; w.append(Data(bytes: &x, count: 2)) }
      u32(36 + n); w.append(Data("WAVEfmt ".utf8)); u32(16); u16(1); u16(1); u32(8000); u32(16000); u16(2); u16(16); w.append(Data("data".utf8)); u32(n); w.append(Data(count: n))
      silence = try? AVAudioPlayer(data: w); silence?.numberOfLoops = -1
    }
    silence?.play()
  }
  func start() { awake(); if pip?.isPictureInPictureActive == false { pip?.startPictureInPicture() } }

  func draw() {
    if layer.status == .failed { layer.flush() }
    guard layer.isReadyForMoreMediaData, let b = buffer() else { return }
    layer.enqueue(b)
  }
  private func buffer() -> CMSampleBuffer? {
    var pb: CVPixelBuffer?
    CVPixelBufferCreate(nil, Int(Floating.size.width), Int(Floating.size.height), kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:], kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary, &pb)
    guard let p = pb else { return nil }
    CVPixelBufferLockBaseAddress(p, [])
    if let c = CGContext(data: CVPixelBufferGetBaseAddress(p), width: CVPixelBufferGetWidth(p), height: CVPixelBufferGetHeight(p), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(p), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
      c.translateBy(x: 0, y: Floating.size.height); c.scaleBy(x: 1, y: -1)
      UIGraphicsPushContext(c); Card.draw(item, page: page, running: running, status: status); UIGraphicsPopContext()
    }
    CVPixelBufferUnlockBaseAddress(p, [])
    var fd: CMVideoFormatDescription?
    CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: p, formatDescriptionOut: &fd)
    var t = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 1), presentationTimeStamp: layer.controlTimebase.map { CMTimebaseGetTime($0) } ?? .zero, decodeTimeStamp: .invalid)
    var sb: CMSampleBuffer?
    guard let f = fd else { return nil }
    CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: p, formatDescription: f, sampleTiming: &t, sampleBufferOut: &sb)
    if let s = sb, let a = CMSampleBufferGetSampleAttachmentsArray(s, createIfNecessary: true) {
      let dict = unsafeBitCast(CFArrayGetValueAtIndex(a, 0), to: CFMutableDictionary.self)
      CFDictionarySetValue(dict, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(), Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
    }
    return sb
  }

  func pictureInPictureController(_ c: AVPictureInPictureController, setPlaying playing: Bool) {}
  func pictureInPictureControllerTimeRangeForPlayback(_ c: AVPictureInPictureController) -> CMTimeRange { CMTimeRange(start: .zero, duration: CMTime(value: 360_000, timescale: 1)) }
  func pictureInPictureControllerIsPlaybackPaused(_ c: AVPictureInPictureController) -> Bool { false }
  func pictureInPictureController(_ c: AVPictureInPictureController, didTransitionToRenderSize s: CMVideoDimensions) {}
  func pictureInPictureController(_ c: AVPictureInPictureController, skipByInterval i: CMTime, completion: @escaping () -> Void) { flip(i.seconds < 0 ? -1 : 1); completion() }
  func pictureInPictureController(_ c: AVPictureInPictureController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler h: @escaping (Bool) -> Void) { h(true) }
  func flip(_ n: Int) { page = (page + n + 3) % 3; draw() }
}

/// Рисунок карточки.
enum Card {
  enum Mood { case sleep, ok, mid, bad }
  static let ink = UIColor(red: 0.114, green: 0.114, blue: 0.122, alpha: 1), gray = UIColor(red: 0.36, green: 0.36, blue: 0.373, alpha: 1)
  static func color(_ m: Mood) -> UIColor {
    switch m { case .sleep: return UIColor(red: 0.357, green: 0.325, blue: 0.294, alpha: 1); case .ok: return UIColor(red: 0.11, green: 0.49, blue: 0.322, alpha: 1)
    case .mid: return UIColor(red: 0.604, green: 0.392, blue: 0.063, alpha: 1); case .bad: return UIColor(red: 0.722, green: 0.227, blue: 0.165, alpha: 1) }
  }
  static func verdict(_ i: Item) -> (Mood, String, String) {
    if i.copy { return (.bad, "Лучше не брать", "Похоже на копию") }
    if let b = i.bad.first { return (.mid, "Есть сомнения", b) }
    if i.good.count > 1 { return (.ok, "Плохого не видно", i.good[0]) }
    return (.mid, "Проверьте магазин", "Пролистайте до отзывов")
  }
  static func text(_ s: String, _ r: CGRect, _ size: CGFloat, _ w: UIFont.Weight = .regular, _ c: UIColor = ink) {
    let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail
    var z = size
    while z > size * 0.62, (s as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: z, weight: w)]).width > r.width { z -= 1 }
    (s as NSString).draw(with: r, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: [.font: UIFont.systemFont(ofSize: z, weight: w), .foregroundColor: c, .paragraphStyle: p], context: nil)
  }
  static func draw(_ item: Item?, page: Int, running: Bool, status: String) {
    let s = Floating.size
    UIColor.white.setFill(); UIRectFill(CGRect(origin: .zero, size: s))
    let v = item.map(verdict) ?? (.sleep, running ? "Жду товар" : "Помощник", running ? "Откройте карточку товара" : "Нажмите «Старт» в приложении")
    color(v.0).setFill(); UIRectFill(CGRect(x: 0, y: 0, width: s.width, height: 134))
    face(v.0, CGRect(x: 24, y: 17, width: 100, height: 100))
    text(v.1, CGRect(x: 144, y: 20, width: 552, height: 54), 44, .bold, .white)
    text(v.2, CGRect(x: 144, y: 76, width: 552, height: 40), 30, .medium, .white)
    guard let i = item else {
      text("Читаю экран только на этом телефоне.", CGRect(x: 28, y: 176, width: 664, height: 44), 34, .semibold)
      text("Перед оплатой и перепиской выключите.", CGRect(x: 28, y: 228, width: 664, height: 44), 34, .regular, gray)
      if running { text(status.isEmpty ? "Вижу строк: 0" : status, CGRect(x: 28, y: 300, width: 664, height: 40), 28, .regular, gray) }
      return
    }
    let w = Store.shared.ways(i).first
    switch page {
    case 0:
      text("\(money(w?.total ?? Store.shared.bare(i))) ₸", CGRect(x: 28, y: 146, width: 664, height: 104), 88, .heavy)
      text(w.map { "с доставкой: \($0.name)" } ?? "без доставки, нужен вес", CGRect(x: 28, y: 254, width: 664, height: 48), 36, .semibold)
      text(w?.days ?? "Впишите вес в «Помощнике»", CGRect(x: 28, y: 304, width: 664, height: 42), 30, .regular, gray)
    case 1:
      let l = i.bad.map { "!  " + $0 } + i.good.map { "+  " + $0 }
      if l.isEmpty { text("Признаков пока не видно, пролистайте товар", CGRect(x: 28, y: 160, width: 664, height: 48), 34) }
      for (n, t) in l.prefix(4).enumerated() { text(t, CGRect(x: 28, y: 152 + CGFloat(n) * 50, width: 664, height: 46), 34, .medium, t.hasPrefix("!") ? color(.bad) : ink) }
    default:
      let cart = w?.cart ?? i.price * 1.03
      let l = [w?.free == true ? "Адрес: Казахстан, пункт выдачи" : "Адрес: склад карго в Китае", "В корзине около \(String(format: "%.2f", cart).replacingOccurrences(of: ".", with: ",")) юаня", (w?.ship ?? 0) > 0 ? "При получении около \(money(w!.ship)) ₸" : w == nil ? "Доставка отдельно, по весу" : "За доставку платить не нужно"]
      for (n, t) in l.enumerated() { text("\(n + 1).  \(t)", CGRect(x: 28, y: 156 + CGFloat(n) * 62, width: 664, height: 52), 36, .semibold) }
    }
    for n in 0..<3 { (n == page ? ink : UIColor(white: 0.8, alpha: 1)).setFill(); UIBezierPath(ovalIn: CGRect(x: 322 + CGFloat(n) * 30, y: 372, width: 14, height: 14)).fill() }
  }
  static func face(_ m: Mood, _ r: CGRect) {
    guard let c = UIGraphicsGetCurrentContext() else { return }
    c.saveGState(); c.translateBy(x: r.minX, y: r.minY); c.scaleBy(x: r.width / 48, y: r.height / 48)
    func fill(_ rgb: (CGFloat, CGFloat, CGFloat), _ p: UIBezierPath) { UIColor(red: rgb.0 / 255, green: rgb.1 / 255, blue: rgb.2 / 255, alpha: 1).setFill(); p.fill() }
    func poly(_ a: [CGFloat]) -> UIBezierPath { let p = UIBezierPath(); p.move(to: CGPoint(x: a[0], y: a[1])); for k in stride(from: 2, to: a.count, by: 2) { p.addLine(to: CGPoint(x: a[k], y: a[k + 1])) }; p.close(); return p }
    fill((233, 173, 102), UIBezierPath(roundedRect: CGRect(x: 5, y: 15, width: 38, height: 28), byRoundingCorners: [.bottomLeft, .bottomRight], cornerRadii: CGSize(width: 4, height: 4)))
    fill((207, 141, 69), poly([9, 6, 39, 6, 43, 15, 5, 15])); fill((251, 227, 189), poly([20, 6, 28, 6, 29, 15, 29, 21, 19, 21, 19, 15]))
    let p = UIBezierPath(); p.lineWidth = 2.6; p.lineCapStyle = .round
    func l(_ a: CGFloat, _ b: CGFloat, _ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: a, y: b)); p.addLine(to: CGPoint(x: x, y: y)) }
    func q(_ a: CGFloat, _ b: CGFloat, _ k: CGFloat, _ d: CGFloat, _ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: a, y: b)); p.addQuadCurve(to: CGPoint(x: x, y: y), controlPoint: CGPoint(x: k, y: d)) }
    switch m {
    case .sleep: q(12, 28, 15, 31, 18, 28); q(30, 28, 33, 31, 36, 28); l(22, 35, 26, 35)
    case .ok: l(15, 26, 15, 28); l(33, 26, 33, 28); q(18, 33, 24, 39, 30, 33)
    case .mid: l(15, 27, 15, 29); l(33, 27, 33, 29); l(20, 36, 28, 36); l(30, 22, 36, 23)
    case .bad: l(12, 23, 18, 26); l(36, 23, 30, 26); l(15, 29, 15, 30); l(33, 29, 33, 30); q(19, 38, 24, 33, 29, 38)
    }
    UIColor(red: 0.227, green: 0.141, blue: 0.07, alpha: 1).setStroke(); p.stroke(); c.restoreGState()
  }
}
