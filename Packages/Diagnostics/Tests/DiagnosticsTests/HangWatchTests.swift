import Synchronization
import Testing

@testable import Diagnostics

struct HangWatchTests {
  private final class Screen: Sendable {
    let answers = Mutex<[@Sendable () -> Void]>([])
    let hangs = Atomic(0)

    func answer() {
      let waiting = answers.withLock { answers in
        defer { answers = [] }
        return answers
      }
      for answer in waiting { answer() }
    }
  }

  private let screen = Screen()
  private let watch: HangWatch

  init() {
    watch = HangWatch { [screen] answer in
      screen.answers.withLock { $0.append(answer) }
    } onHang: { [screen] in
      screen.hangs.add(1, ordering: .relaxed)
    }
  }

  @Test func staysQuietWhileTheScreenAnswers() {
    watch.setActive(true)
    for _ in 0..<20 {
      watch.tick()
      screen.answer()
    }
    #expect(screen.hangs.load(ordering: .relaxed) == 0)
  }

  @Test func reportsAHangOnceAndThenEveryTenSeconds() {
    watch.setActive(true)
    for _ in 0..<4 { watch.tick() }
    #expect(screen.hangs.load(ordering: .relaxed) == 1)
    for _ in 0..<7 { watch.tick() }
    #expect(screen.hangs.load(ordering: .relaxed) == 2)
    screen.answer()
    for _ in 0..<2 { watch.tick() }
    #expect(screen.hangs.load(ordering: .relaxed) == 2)
  }

  @Test func ignoresAnAppInTheBackground() {
    watch.setActive(true)
    watch.tick()
    watch.setActive(false)
    for _ in 0..<20 { watch.tick() }
    #expect(screen.hangs.load(ordering: .relaxed) == 0)
  }
}
