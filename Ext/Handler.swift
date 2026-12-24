import CoreImage
import Network
import ReplayKit

/// Раз в полторы секунды передаёт уменьшенный снимок экрана в само приложение, внутри телефона (127.0.0.1).
/// Ничего не сохраняет и в интернет не отправляет.
final class Handler: RPBroadcastSampleHandler {
  private let queue = DispatchQueue(label: "reader")
  private let context = CIContext(options: [.cacheIntermediates: false])
  private var link: NWConnection?
  private var ready = false, sending = false, last = Date.distantPast, failures = 0

  override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) { queue.async { self.connect() } }

  private func connect() {
    let c = NWConnection(host: "127.0.0.1", port: 47813, using: .tcp)
    link = c
    c.stateUpdateHandler = { [weak self] s in
      guard let self = self, self.link === c else { return }
      switch s {
      case .ready: self.ready = true; self.sending = false; self.failures = 0
      case .failed, .waiting: self.retry(c)
      default: break
      }
    }
    c.start(queue: queue)
  }
  private func retry(_ c: NWConnection) {
    ready = false; link = nil; c.cancel(); failures += 1
    if failures > 20 {
      finishBroadcastWithError(NSError(domain: "ShopHelper", code: 1, userInfo: [NSLocalizedDescriptionKey: "Откройте «Помощник» и нажмите «Старт» ещё раз"]))
      return
    }
    queue.asyncAfter(deadline: .now() + 1) { [weak self] in self?.connect() }
  }

  override func processSampleBuffer(_ b: CMSampleBuffer, with type: RPSampleBufferType) {
    guard type == .video, let pixels = CMSampleBufferGetImageBuffer(b) else { return }
    queue.sync {
      guard ready, !sending, Date().timeIntervalSince(last) > 1.5, let link = link else { return }
      autoreleasepool {
        let image = CIImage(cvPixelBuffer: pixels)
        let k = min(1, 1700 / max(image.extent.width, image.extent.height))
        guard let jpg = context.jpegRepresentation(of: image.transformed(by: CGAffineTransform(scaleX: k, y: k)), colorSpace: CGColorSpaceCreateDeviceRGB()) else { return }
        last = Date(); sending = true
        var n = UInt32(jpg.count).bigEndian
        var packet = Data(bytes: &n, count: 4); packet.append(jpg)
        link.send(content: packet, completion: .contentProcessed { [weak self] e in
          guard let self = self else { return }
          self.sending = false
          if e != nil, self.link === link { self.retry(link) }
        })
      }
    }
  }
  override func broadcastFinished() { queue.async { self.link?.cancel(); self.link = nil } }
}
