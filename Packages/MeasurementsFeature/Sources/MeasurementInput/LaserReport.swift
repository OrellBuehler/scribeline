import Foundation

public struct LaserReport: Equatable, Sendable {
  private struct Line: Equatable, Sendable {
    let date: Date
    let text: String
    var count = 1
  }

  private var lines: [Line] = []

  public var isEmpty: Bool { lines.isEmpty }

  public var text: String {
    lines
      .map { "\($0.date.formatted(.iso8601)) \($0.text)" + ($0.count > 1 ? " (\($0.count) times)" : "") }
      .joined(separator: "\n")
  }

  mutating func add(_ text: String, at date: Date = Date()) {
    if lines.last?.text == text {
      lines[lines.count - 1].count += 1
    } else {
      lines.append(Line(date: date, text: text))
      if lines.count > 300 { lines.removeFirst() }
    }
  }
}
