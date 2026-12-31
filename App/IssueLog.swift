import Diagnostics
import ScribelineStore

nonisolated struct IssueLog: IssueReporter {
  static func start() {
    #if DEBUG
      IssueReporters.current.append(IssueLog())
    #else
      IssueReporters.current = [IssueLog()]
    #endif
  }

  func reportIssue(
    _ message: @autoclosure () -> String?,
    severity: IssueSeverity,
    fileID: StaticString,
    filePath: StaticString,
    line: UInt,
    column: UInt
  ) {
    let text = "\(fileID):\(line) \(message() ?? "")"
    switch severity {
    case .warning: log(for: fileID).warning(text)
    case .error: log(for: fileID).error(text)
    }
  }

  func reportIssue(
    _ error: any Error,
    _ message: @autoclosure () -> String?,
    fileID: StaticString,
    filePath: StaticString,
    line: UInt,
    column: UInt
  ) {
    log(for: fileID).error("\(fileID):\(line) \(message() ?? "")", error)
  }

  private func log(for fileID: StaticString) -> Log {
    "\(fileID)".hasPrefix("SQLiteData/") ? .iCloud : .app
  }
}
