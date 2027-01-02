import Foundation
import Synchronization

final class HangWatch: Sendable {
  private struct State {
    var isActive = false
    var isWaiting = false
    var seconds = 0
  }

  private let state = Mutex(State())
  private let ping: @Sendable (@escaping @Sendable () -> Void) -> Void
  private let onHang: @Sendable () -> Void

  init(
    ping: @escaping @Sendable (@escaping @Sendable () -> Void) -> Void = { DispatchQueue.main.async(execute: $0) },
    onHang: @escaping @Sendable () -> Void
  ) {
    self.ping = ping
    self.onHang = onHang
  }

  func run() {
    let thread = Thread { [self] in
      while true {
        Thread.sleep(forTimeInterval: 1)
        tick()
      }
    }
    thread.name = "Diagnostics hang watch"
    thread.start()
  }

  func setActive(_ isActive: Bool) {
    state.withLock { state in
      state.isActive = isActive
      state.seconds = 0
    }
  }

  func tick() {
    let (needsPing, seconds) = state.withLock { state in
      guard state.isActive else { return (false, 0) }
      if state.isWaiting {
        state.seconds += 1
        return (false, state.seconds)
      }
      state.isWaiting = true
      state.seconds = 0
      return (true, 0)
    }
    if needsPing { ping { self.answer() } }
    if seconds == 2 || seconds > 0 && seconds.isMultiple(of: 10) {
      Log.app.error("the screen has not reacted for \(seconds) s")
      onHang()
    }
  }

  private func answer() {
    let seconds = state.withLock { state in
      defer {
        state.isWaiting = false
        state.seconds = 0
      }
      return state.seconds
    }
    if seconds >= 2 { Log.app.warning("the screen reacts again after about \(seconds) s") }
  }
}
