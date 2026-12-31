#if canImport(OSLog)
  import OSLog

  public actor SystemLog {
    public static let shared = SystemLog()

    private var end: Date?

    public func copyProblems() {
      let start = end
      let now = Date()
      end = now
      do {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        var found: [Message: (date: Date, count: Int)] = [:]
        for case let entry as OSLogEntryLog in try store.getEntries(at: start.map { store.position(date: $0) }) {
          guard entry.date > start ?? .distantPast, entry.date <= now, entry.isProblem else { continue }
          let message = Message(
            level: entry.level == .error || entry.level == .fault ? .error : .info,
            text: "[\(entry.subsystem):\(entry.category)] \(entry.text)"
          )
          if let known = found[message] {
            found[message] = (known.date, known.count + 1)
          } else {
            found[message] = (entry.date, 1)
          }
        }
        for (message, (date, count)) in found.sorted(by: { $0.value.date < $1.value.date }).suffix(200) {
          let text = message.text.redacted + (count > 1 ? " (\(count) times)" : "")
          LogFiles.shared.write(LogEntry(date: date, level: message.level, area: "system", message: text))
        }
      } catch {
        Log.app.warning("the system log can't be read", error)
      }
    }

    private struct Message: Hashable {
      let level: LogEntry.Level
      let text: String
    }
  }

  extension OSLogEntryLog {
    fileprivate var text: String {
      composedMessage.contains("<compose failure") ? "iOS gives no text, from \(sender)" : composedMessage
    }

    fileprivate var isProblem: Bool {
      if subsystem == Log.subsystem { return false }
      if subsystem == "com.apple.runtime-issues", composedMessage.hasPrefix("Caught error") { return false }
      if level == .error || level == .fault { return true }
      return subsystem == "com.apple.cloudkit" && composedMessage.localizedStandardContains("error")
    }
  }
#endif
