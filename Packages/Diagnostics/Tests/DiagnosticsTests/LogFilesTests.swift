import Foundation
import Testing

@testable import Diagnostics

struct LogFilesTests {
  let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

  private func write(_ messages: String..., to files: LogFiles) {
    for message in messages { files.write(LogEntry(level: .info, area: "scan", message: message)) }
  }

  @Test func readsBackWhatItWrote() throws {
    let files = LogFiles(folder: folder)
    files.start()
    files.write(LogEntry(level: .warning, area: "app", message: "two\nlines\n\nand  spaces"))
    files.write(LogEntry(level: .debug, area: "shopping", message: "one line"))

    let entries = files.entries()
    #expect(entries.map(\.message) == ["two\nlines\nand  spaces", "one line"])
    #expect(entries.map(\.level) == [.warning, .debug])
    #expect(entries.map(\.area) == ["app", "shopping"])
    #expect(abs(try #require(entries.first).date.timeIntervalSinceNow) < 5)
  }

  @Test func writesNothingBeforeTheStart() {
    let files = LogFiles(folder: folder)
    write("lost", to: files)
    #expect(files.entries().isEmpty)
    #expect(!FileManager.default.fileExists(atPath: folder.path()))
  }

  @Test func everyLineIsInTheFileAtOnce() throws {
    let files = LogFiles(folder: folder)
    files.start()
    write("scan started", to: files)
    let other = LogFiles(folder: folder)
    #expect(other.entries().map(\.message) == ["scan started"])
  }

  @Test func countsRepeatedLines() {
    let files = LogFiles(folder: folder)
    files.start()
    write("a", "a", "a", "b", "a", "a", to: files)
    #expect(files.entries().map(\.message) == ["a", "a (2 more times)", "b", "a", "a (1 more times)"])
    write("a", to: files)
    #expect(files.entries().map(\.message).last == "a")
  }

  @Test func keepsEarlierRunsAndPutsLateLinesInOrder() {
    let files = LogFiles(folder: folder)
    files.start()
    write("first run", to: files)
    files.start()
    files.write(LogEntry(date: Date() + 1, level: .info, area: "app", message: "second"))
    files.write(LogEntry(date: Date(), level: .error, area: "system", message: "first"))
    #expect(files.entries().map(\.message) == ["first run", "first", "second"])
  }

  @Test func problemsAreThoseOfTheApp() {
    let areas = ["app", "system"].map { LogEntry(level: .error, area: $0, message: "") }
    #expect(areas.map(\.isProblem) == [true, false])
  }

  @Test func removesTheOldestFiles() throws {
    let files = LogFiles(folder: folder, maxFileSize: 1000, maxFileCount: 3)
    files.start()
    for number in 0..<200 { write("line \(number)", to: files) }
    let messages = files.entries().map(\.message)
    #expect(messages.last == "line 199")
    #expect(messages.count < 100)
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path()).count == 3)
  }

  @Test func continuesTheLastFileWhileItIsSmall() throws {
    for run in 0..<30 {
      let files = LogFiles(folder: folder)
      files.start()
      write("run \(run)", to: files)
    }
    let files = LogFiles(folder: folder)
    #expect(files.entries().map(\.message) == (0..<30).map { "run \($0)" })
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path()).count == 1)
  }

  @Test func exportsRunsAndReports() throws {
    let files = LogFiles(folder: folder)
    files.start()
    write("scan started", to: files)
    for number in 0..<7 {
      files.addReport(Data(#"{"crash": \#(number)}"#.utf8), at: Date(timeIntervalSince1970: Double(number)))
    }

    let exports = folder.appending(path: "export", directoryHint: .isDirectory)
    let url = try files.export(to: exports)
    let text = try String(contentsOf: url, encoding: .utf8)
    #expect(text.contains(" info    scan         scan started\n"))
    #expect(!text.contains(#"{"crash":1}"#))
    #expect(text.contains(#"{"crash":2}"#) && text.contains(#"{"crash":6}"#))
    #expect(url.lastPathComponent.wholeMatch(of: /Scribeline diagnostics \d{4}-\d\d-\d\d \d\d\.\d\d\.txt/) != nil)

    _ = try files.export(to: exports, at: Date(timeIntervalSince1970: 0))
    #expect(try FileManager.default.contentsOfDirectory(atPath: exports.path()).count == 1)
  }

  @Test func startsANewLineAfterAnUnfinishedOne() throws {
    let files = LogFiles(folder: folder)
    files.start()
    write("complete", to: files)
    let file = folder.appending(path: "00000001.log")
    try Data(contentsOf: file).dropLast(4).write(to: file)
    files.start()
    write("next run", to: files)
    #expect(files.entries().map(\.message) == ["compl", "next run"])
  }

  @Test func keepsReportsItCannotRead() throws {
    let files = LogFiles(folder: folder)
    files.start()
    files.addReport(Data("crash in /var/mobile/Küche.pdf".utf8))
    let text = try String(contentsOf: files.export(to: folder.appending(path: "export")), encoding: .utf8)
    #expect(text.contains("crash in <file>.pdf"))
  }

  @Test func hidesNamesInReports() throws {
    let files = LogFiles(folder: folder)
    files.start()
    let json = ##"{"crash": [{"reason": "No file \/var\/mobile\/Küche.pdf", "signal": 6}]}"##
    files.addReport(Data(json.utf8))
    let text = try String(contentsOf: files.export(to: folder.appending(path: "export")), encoding: .utf8)
    #expect(text.contains("No file <file>.pdf"))
    #expect(text.contains(##""signal":6"##))
    #expect(!text.contains("Küche"))
  }

  @Test func manyThreadsCanWrite() async {
    let files = LogFiles(folder: folder)
    files.start()
    await withTaskGroup(of: Void.self) { group in
      for number in 0..<500 {
        group.addTask { files.write(LogEntry(level: .debug, area: "scan", message: "\(number)")) }
      }
    }
    #expect(Set(files.entries().map(\.message)).count == 500)
  }
}
