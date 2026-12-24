import Foundation
import Network

/// Принимает снимки от чтения экрана. Слушает только сам телефон.
final class Server {
  var onFrame: ((Data) -> Void)?
  var onState: ((Bool) -> Void)?
  private var listener: NWListener?
  private var current: NWConnection?
  private let queue = DispatchQueue(label: "server")

  func start() {
    let p = NWParameters.tcp
    p.allowLocalEndpointReuse = true
    p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: 47813)
    guard let l = try? NWListener(using: p) else { return }
    listener = l
    l.stateUpdateHandler = { [weak self] s in
      if case .failed = s { self?.listener = nil; self?.queue.asyncAfter(deadline: .now() + 1) { self?.start() } }
    }
    l.newConnectionHandler = { [weak self] c in
      guard let self = self else { return }
      self.current?.cancel(); self.current = c
      c.stateUpdateHandler = { [weak self] s in
        guard let self = self, self.current === c else { return }
        switch s {
        case .ready: self.onState?(true); self.head(c)
        case .failed, .cancelled: self.end(c)
        default: break
        }
      }
      c.start(queue: self.queue)
    }
    l.start(queue: queue)
  }
  private func end(_ c: NWConnection) { if current === c { current = nil; onState?(false) } }
  private func head(_ c: NWConnection) {
    c.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] d, _, _, e in
      guard let self = self, let d = d, d.count == 4, e == nil else { self?.end(c); return }
      let n = d.reduce(0) { $0 << 8 | Int($1) }
      guard n > 0, n < 8_000_000 else { c.cancel(); return }
      c.receive(minimumIncompleteLength: n, maximumLength: n) { [weak self] d, _, _, e in
        guard let self = self, let d = d, d.count == n, e == nil else { self?.end(c); return }
        self.onFrame?(d); self.head(c)
      }
    }
  }
}
