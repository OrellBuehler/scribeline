import Foundation

#if canImport(os)
  import os
#endif

public struct Log: Sendable {
  public static let app = Log("app")
  public static let storage = Log("storage")
  public static let iCloud = Log("icloud")
  public static let projects = Log("projects")
  public static let scan = Log("scan")
  public static let photos = Log("photos")
  public static let plans = Log("plans")
  public static let models = Log("models")
  public static let measurements = Log("measurements")
  public static let laser = Log("laser")
  public static let shopping = Log("shopping")
  public static let export = Log("export")

  private let area: String

  private init(_ area: String) {
    self.area = area
  }

  public func debug(_ message: String) {
    write(.debug, message)
  }

  public func info(_ message: String) {
    write(.info, message)
  }

  public func warning(_ message: String, _ error: (any Error)? = nil) {
    write(.warning, message, error)
  }

  public func error(_ message: String, _ error: (any Error)? = nil) {
    write(.error, message, error)
  }

  private func write(_ level: LogEntry.Level, _ message: String, _ error: (any Error)? = nil) {
    let text = ([message] + (error.map { [describe($0)] } ?? [])).joined(separator: ": ").redacted
    LogFiles.shared.write(LogEntry(level: level, area: area, message: text))
    #if canImport(os)
      Logger(subsystem: Self.subsystem, category: area).log(level: level.type, "\(text, privacy: .public)")
    #endif
  }

  #if canImport(os)
    static let subsystem = "ch.orellbuehler.scribeline.diagnostics"
  #endif
}

#if canImport(os)
  extension LogEntry.Level {
    fileprivate var type: OSLogType {
      switch self {
      case .debug: .debug
      case .info: .info
      case .warning: .default
      case .error: .error
      }
    }
  }
#endif
