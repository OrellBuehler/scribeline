import Foundation
import ScribelineStore
import Testing
import ZIPFoundation

@testable import ExportData

@Suite struct ExportTests {
  let database: any DatabaseWriter
  let sample: FullProject
  let folder = URL.temporaryDirectory.appending(path: "export-\(UUID())", directoryHint: .isDirectory)

  init() throws {
    database = try appDatabase()
    sample = try database.write { try FullProject(in: $0) }
  }

  @Test func containsEveryFileOfTheProject() async throws {
    let export = try await database.exportProject(sample.project.id, in: folder)
    let entries = try unzip(export.url)
    #expect(export.url.lastPathComponent == "Oak floor.zip")
    #expect(export.manifest.files.count == sample.paths.count + 1)
    for file in export.manifest.files where file.id != sample.missingFile.id {
      #expect(file.path == sample.paths[file.id])
      #expect(entries[file.path ?? ""] == sample.contents[file.id])
    }
    let drawing = try #require(export.manifest.planDrawings.first)
    #expect(drawing.path == "plans/drawings/Upper floor.papermarkup")
    #expect(entries[drawing.path] == sample.drawing)
    #expect(entries.count == sample.paths.count + 2)
  }

  @Test func containsEveryRecordOfTheProject() async throws {
    let export = try await database.exportProject(sample.project.id, in: folder)
    let json = try #require(try unzip(export.url)["project.json"])
    let object = try #require(try JSONSerialization.jsonObject(with: json) as? [String: Any])
    let keys = [
      "projects": "project", "rooms": "rooms", "steps": "steps", "stepDependencies": "stepDependencies",
      "stepMeasurements": "stepMeasurements", "storedFiles": "files", "photos": "photos",
      "measuredLengths": "measurements", "plans": "plans", "planMarkups": "planDrawings", "planPins": "planPins",
      "modelAssets": "models", "parts": "parts", "purchases": "purchases", "floorCoverings": "floorCoverings",
    ]
    let counts = try await database.read { db in
      let tables = try String.fetchAll(db, sql: "SELECT name FROM sqlite_schema WHERE type = 'table'")
        .filter { !["grdb_migrations", "fileContents"].contains($0) && !$0.hasPrefix("sqlite") }
      return try Dictionary(uniqueKeysWithValues: tables.map { table in
        (table, try Int.fetchOne(db, sql: "SELECT count(*) FROM \"\(table)\"") ?? 0)
      })
    }
    #expect(Set(counts.keys) == Set(keys.keys))
    let fromOtherProject = ["projects": 1, "steps": 1, "plans": 1, "storedFiles": 1]
    for (table, key) in keys {
      let count = (object[key] as? [Any])?.count ?? (object[key] is [String: Any] ? 1 : 0)
      #expect(count > 0, "\(table)")
      #expect(count == (counts[table] ?? 0) - fromOtherProject[table, default: 0], "\(table)")
    }
  }

  @Test func readsBackFromJSON() async throws {
    let export = try await database.exportProject(sample.project.id, in: folder)
    let json = try #require(try unzip(export.url)["project.json"])
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      try Date(try decoder.singleValueContainer().decode(String.self), strategy: timestamp)
    }
    let manifest = try decoder.decode(ProjectManifest.self, from: json)
    #expect(manifest.project == sample.project)
    #expect(manifest.rooms == export.manifest.rooms)
    #expect(manifest.measurements == SampleData.measurements)
    #expect(manifest.photos == export.manifest.photos)
    #expect(manifest.models == export.manifest.models)
    #expect(manifest.planDrawings == export.manifest.planDrawings)
    #expect(manifest.floorCoverings == export.manifest.floorCoverings)
    #expect(manifest.files.map(\.path) == export.manifest.files.map(\.path))
  }

  @Test func saysWhichFilesAreNotDownloaded() async throws {
    let export = try await database.exportProject(sample.project.id, in: folder)
    #expect(export.manifest.missingFileCount == 1)
    let missing = export.manifest.files.first { $0.path == nil }
    #expect(missing?.name == sample.missingFile.name)
  }

  @Test func countsFilesWhoseRecordIsMissing() async throws {
    try await database.write { db in
      try Photo.insert { Photo(projectID: sample.project.id, fileID: UUID(), depthFileID: UUID()) }.execute(db)
    }
    let export = try await database.exportProject(sample.project.id, in: folder)
    #expect(export.manifest.missingFileCount == 3)
  }

  @Test func keepsMilliseconds() async throws {
    let days = (0..<1000).map { Date(timeIntervalSince1970: 1_798_000_000 + Double($0) / 1000) }
    try await database.write { db in
      try Step.insert { days.map { Step(projectID: sample.project.id, title: "Step", completedAt: $0) } }.execute(db)
    }
    let export = try await database.exportProject(sample.project.id, in: folder)
    let json = try #require(try unzip(export.url)["project.json"])
    let text = String(decoding: json, as: UTF8.self)
    for number in 0..<1000 {
      let milliseconds = String(repeating: "0", count: 3 - String(number).count) + String(number)
      #expect(text.contains("\"2026-12-23T04:26:40.\(milliseconds)Z\""))
    }
  }

  @Test func exportsAnEmptyProject() async throws {
    let project = Project(name: "../Küche: \"neu\"")
    try await database.write { try Project.insert { project }.execute($0) }
    let export = try await database.exportProject(project.id, in: folder)
    #expect(export.url.lastPathComponent == "-Küche- -neu-.zip")
    #expect(try unzip(export.url).keys.sorted() == ["project.json"])
    #expect(export.byteCount > 0)
  }

  @Test func replacesThePreviousExport() async throws {
    let first = try await database.exportProject(sample.project.id, in: folder)
    let second = try await database.exportProject(sample.project.id, in: folder)
    #expect(!FileManager.default.fileExists(atPath: first.url.path(percentEncoded: false)))
    #expect(FileManager.default.fileExists(atPath: second.url.path(percentEncoded: false)))
  }

  @Test func leavesNothingBehindWhenCancelled() async throws {
    let (progress, report) = AsyncStream.makeStream(of: Double.self)
    let resume = DispatchSemaphore(value: 0)
    let task = Task { [database, sample, folder] in
      try await database.exportProject(sample.project.id, in: folder) {
        report.yield($0)
        resume.wait()
        resume.signal()
      }
    }
    for await _ in progress { break }
    task.cancel()
    resume.signal()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).isEmpty)
  }

  @Test func failsForADeletedProject() async throws {
    await #expect(throws: CocoaError.self) { try await database.exportProject(UUID(), in: folder) }
  }

  private func unzip(_ url: URL) throws -> [String: Data] {
    let zip = try Archive(url: url, accessMode: .read)
    var entries: [String: Data] = [:]
    for entry in zip {
      var data = Data()
      _ = try zip.extract(entry) { data.append($0) }
      #expect(entries.updateValue(data, forKey: entry.path) == nil)
    }
    return entries
  }
}
