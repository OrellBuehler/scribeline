import Foundation
import Synchronization

public final class LogFiles: Sendable {
  public static let shared = LogFiles(
    folder: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appending(path: "Diagnostics", directoryHint: .isDirectory))

  private struct Current {
    var file: FileHandle?
    var size = 0
    var last: LogEntry?
    var repeats = 0
  }

  private let folder: URL
  private let maxFileSize: Int
  private let maxFileCount: Int
  private let current = Mutex(Current())

  init(folder: URL, maxFileSize: Int = 512_000, maxFileCount: Int = 20) {
    self.folder = folder
    self.maxFileSize = maxFileSize
    self.maxFileCount = maxFileCount
  }

  public func start() {
    current.withLock { current in
      try? current.file?.close()
      current = Current()
      if let last = files.last, let file = try? FileHandle(forWritingTo: last), let size = try? file.seekToEnd(), size < maxFileSize {
        current.file = file
        current.size = Int(size)
        try? file.write(contentsOf: Data("\n".utf8))
      } else {
        openFile(&current)
      }
    }
  }

  func write(_ entry: LogEntry) {
    current.withLock { current in
      guard current.file != nil else { return }
      if let last = current.last, (last.level, last.area, last.message) == (entry.level, entry.area, entry.message) {
        current.repeats += 1
        return
      }
      writeRepeats(&current)
      current.last = entry
      append(entry, &current)
    }
  }

  public func entries() -> [LogEntry] {
    flush()
    return files.flatMap { entries(in: $0) }
  }

  public func export(
    to folder: URL = URL.temporaryDirectory.appending(path: "Diagnostics", directoryHint: .isDirectory), at date: Date = Date()
  ) throws -> URL {
    flush()
    try? FileManager.default.removeItem(at: folder)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let day = date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    let time = date.formatted(Date.ISO8601FormatStyle(timeZone: .current).time(includingFractionalSeconds: false))
    let url = folder.appending(
      path: "Scribeline diagnostics \(day) \(time.prefix(5).replacing(":", with: ".")).txt", directoryHint: .notDirectory)

    let runs = files.map { entries(in: $0).map(\.line).joined(separator: "\n") }
    let reports = reports.map { report in
      "Report from iOS, \(report.deletingPathExtension().lastPathComponent)\n"
        + String(decoding: (try? Data(contentsOf: report)) ?? Data(), as: UTF8.self)
    }
    let text = (runs + reports).joined(separator: "\n\n") + "\n"
    try Data(text.utf8).write(to: url, options: .atomic)
    return url
  }

  func addReport(_ json: Data, at date: Date = Date()) {
    let name = date.formatted(Date.ISO8601FormatStyle(timeSeparator: .omitted, includingFractionalSeconds: true))
    let url = folder.appending(path: "\(name).json", directoryHint: .notDirectory)
    let report = (try? JSONSerialization.jsonObject(with: json)).flatMap {
      try? JSONSerialization.data(withJSONObject: redacted($0), options: .withoutEscapingSlashes)
    }
    try? (report ?? Data(String(decoding: json, as: UTF8.self).redacted.utf8)).write(to: url)
    remove(reports.dropLast(5))
  }

  private var files: [URL] { files(withExtension: "log") }
  private var reports: [URL] { files(withExtension: "json") }

  private func files(withExtension pathExtension: String) -> [URL] {
    ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
      .filter { $0.pathExtension == pathExtension }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  private func remove(_ files: some Sequence<URL>) {
    for file in files { try? FileManager.default.removeItem(at: file) }
  }

  private func entries(in file: URL) -> [LogEntry] {
    let text = String(decoding: (try? Data(contentsOf: file)) ?? Data(), as: UTF8.self)
    return LogEntry.entries(in: text).enumerated()
      .sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }
      .map(\.element)
  }

  private func flush() {
    current.withLock { writeRepeats(&$0) }
  }

  private func writeRepeats(_ current: inout Current) {
    guard current.repeats > 0, let last = current.last else { return }
    append(LogEntry(level: last.level, area: last.area, message: "\(last.message) (\(current.repeats) more times)"), &current)
    current.repeats = 0
    current.last = nil
  }

  private func append(_ entry: LogEntry, _ current: inout Current) {
    if current.size > maxFileSize { openFile(&current) }
    let data = Data((entry.line + "\n").utf8)
    try? current.file?.write(contentsOf: data)
    current.size += data.count
  }

  private func openFile(_ current: inout Current) {
    var folder = folder
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? folder.setResourceValues(values)

    let files = files
    let number = files.last.flatMap { Int($0.deletingPathExtension().lastPathComponent) } ?? 0
    let url = folder.appending(path: String(format: "%08d.log", number + 1), directoryHint: .notDirectory)
    try? Data().write(to: url)
    try? current.file?.close()
    current.file = try? FileHandle(forWritingTo: url)
    current.size = 0
    remove(files.dropLast(maxFileCount - 1))
  }
}

private func redacted(_ json: Any) -> Any {
  switch json {
  case let text as String: text.redacted
  case let list as [Any]: list.map(redacted)
  case let object as [String: Any]: object.mapValues(redacted)
  default: json
  }
}
