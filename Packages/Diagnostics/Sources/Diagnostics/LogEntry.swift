import Foundation

public struct LogEntry: Equatable, Sendable {
  public enum Level: String, CaseIterable, Sendable {
    case debug, info, warning, error
  }

  public let date: Date
  public let level: Level
  public let area: String
  public let message: String

  public var isProblem: Bool { area != "system" && (level == .warning || level == .error) }

  init(date: Date = Date(), level: Level, area: String, message: String) {
    self.date = date
    self.level = level
    self.area = area
    self.message = message
  }

  var line: String {
    let start = "\(date.formatted(Self.dateStyle)) \(level.rawValue.padded(to: 7)) \(area.padded(to: 12)) "
    return start + message.split(whereSeparator: \.isNewline).joined(separator: "\n" + Self.indent)
  }

  static func entries(in text: String) -> [LogEntry] {
    var entries: [LogEntry] = []
    for line in text.split(separator: "\n") {
      if line.hasPrefix(indent) {
        guard let last = entries.popLast() else { continue }
        let message = last.message + "\n" + line.dropFirst(indent.count)
        entries.append(LogEntry(date: last.date, level: last.level, area: last.area, message: message))
      } else {
        let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
        guard parts.count == 4, let date = try? Date(String(parts[0]), strategy: dateStyle),
          let level = Level(rawValue: String(parts[1]))
        else { continue }
        let message = parts[3].drop { $0 == " " }
        entries.append(LogEntry(date: date, level: level, area: String(parts[2]), message: String(message)))
      }
    }
    return entries
  }

  private static let indent = "    "
  private static let dateStyle = Date.ISO8601FormatStyle(
    timeZoneSeparator: .colon, includingFractionalSeconds: true, timeZone: .current)
}

extension String {
  fileprivate func padded(to count: Int) -> String {
    padding(toLength: max(count, self.count), withPad: " ", startingAt: 0)
  }
}
