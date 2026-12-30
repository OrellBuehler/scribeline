import Foundation
import ScribelineStore
import Testing
import ZIPFoundation

@testable import ExportData

@Suite struct ImportTests {
  let database: any DatabaseWriter
  let sample: FullProject
  let folder = URL.temporaryDirectory.appending(path: "export-\(UUID())", directoryHint: .isDirectory)

  init() throws {
    database = try appDatabase()
    sample = try database.write { try FullProject(in: $0) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  }

  @Test func bringsEverythingToAnotherPhone() async throws {
    let export = try await database.exportProject(sample.project.id, in: folder)
    let shared = try await SharedProject.open(export.url)
    #expect(shared.missingFileCount == 1)
    #expect(shared.byteCount == (try unzip(export.url)).values.reduce(0) { $0 + $1.count })

    let phone = try appDatabase()
    let (progress, report) = AsyncStream.makeStream(of: Double.self)
    let project = try await phone.importProject(shared) { report.yield($0) }
    report.finish()
    #expect(await progress.reduce(0) { max($0, $1) } == 1)
    let imported = try await phone.read { try ProjectManifest(of: project, in: $0) }
    #expect(project == shared.manifest.project)
    #expect(imported.rooms == shared.manifest.rooms)
    #expect(imported.floorCoverings == shared.manifest.floorCoverings)
    #expect(Set(imported.steps) == Set(shared.manifest.steps))
    #expect(Set(imported.measurements) == Set(shared.manifest.measurements))
    #expect(Set(imported.photos) == Set(shared.manifest.photos))
    #expect(Set(imported.plans) == Set(shared.manifest.plans))

    let again = try await phone.exportProject(project.id, in: folder.appending(path: "again"))
    #expect(again.manifest.missingFileCount == 0)
    #expect(again.manifest.files.count == sample.contents.count)
    let before = try unzip(export.url).filter { $0.key != "project.json" }
    #expect(try unzip(again.url).filter { $0.key != "project.json" } == before)

    var expected = try records(of: export.url)
    expected["files"] = (expected["files"] as? [[String: Any]])?.filter { $0["path"] != nil }
    #expect(try withoutIDs(records(of: again.url)) == withoutIDs(expected))
  }

  @Test func givesEveryRecordANewIDAndKeepsLinks() async throws {
    let export = try await database.exportProject(sample.project.id, in: folder)
    let old = export.manifest
    let new = try SharedProject(export.url).manifest
    #expect(Set(try ids(in: old)).isDisjoint(with: try ids(in: new)))

    #expect(new.rooms[0].projectID == new.project.id)
    let shape = try #require(new.rooms[0].shape)
    #expect(shape.openings.count == old.rooms[0].shape?.openings.count)
    for opening in shape.openings { #expect(shape.walls.contains { $0.id == opening.wallID }) }
    for (old, new) in zip(old.measurements, new.measurements) {
      if case .wallLength(let id) = new.placement { #expect(shape.walls.contains { $0.id == id }) }
      #expect((old.placement == nil) == (new.placement == nil))
    }
    let photo = try #require(new.photos.first { $0.stepID != nil })
    #expect(new.steps.first { $0.id == photo.stepID }?.title == SampleData.steps[1].title)
    #expect(new.files.first { $0.id == photo.fileID }?.path == "photos/2026-12-23 Lay the underlay.jpg")
    #expect(new.models[0].originalFileIDs.allSatisfy { id in new.files.contains { $0.id == id } })
    #expect(new.floorCoverings[0].roomID == new.rooms[0].id)
    #expect(new.floorCoverings[0].purchaseID == new.purchases[0].id)
  }

  @Test func leavesOtherProjectsAlone() async throws {
    let before = try await database.read(rows)
    let export = try await database.exportProject(sample.project.id, in: folder)
    let first = try await database.importProject(SharedProject(export.url))
    let second = try await database.importProject(SharedProject(export.url))
    #expect([first.name, second.name] == ["Oak floor 2", "Oak floor 3"])
    #expect(try await database.read(rows).isSuperset(of: before))
    try await database.write { db in
      try Project.find(first.id).delete().execute(db)
      try Project.find(second.id).delete().execute(db)
    }
    #expect(try await database.read(rows) == before)
  }

  @Test func bringsAnArchivedProjectBack() async throws {
    try await database.write { [id = sample.project.id] db in
      try Project.find(id).update { $0.archivedAt = #bind(Date()) }.execute(db)
    }
    let export = try await database.exportProject(sample.project.id, in: folder)
    #expect(try await database.importProject(SharedProject(export.url)).archivedAt == nil)
  }

  @Test func readsTheFirstFormat() async throws {
    let json = try #require(Bundle.module.url(forResource: "format-1", withExtension: "json", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: json)
    let records = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let listed = (records["files"] as? [[String: Any]] ?? []) + (records["planDrawings"] as? [[String: Any]] ?? [])
    let paths = listed.compactMap { $0["path"] as? String }
    let shared = try SharedProject(pack([("project.json", data)] + paths.map { ($0, Data($0.utf8)) }))
    #expect(shared.missingFileCount == 1)
    let project = try await database.importProject(shared)
    let manifest = try await database.read { try ProjectManifest(of: project, in: $0) }
    #expect(manifest.photos.count == 3)
    #expect(manifest.plans.count == 2)
    #expect(manifest.models.map(\.originalFileIDs.count) == [2])
    #expect(manifest.rooms.map(\.shape?.walls.count) == [6])
    #expect(manifest.steps.count == 4)
    #expect(manifest.purchases.map(\.remainingQuantity) == [9])
    #expect(manifest.parts.count == 1)
  }

  @Test func keepsMilliseconds() async throws {
    let times = (0..<1000).map { number in
      "2026-12-23T04:26:40.\(String(repeating: "0", count: 3 - String(number).count))\(number)Z"
    }
    let url = try await changed { records in
      let step = (records["steps"] as? [[String: Any]] ?? [])[0]
      records["steps"] = times.map { step.merging(["id": UUID().uuidString, "completedAt": $0]) { $1 } }
      records["stepMeasurements"] = []
      records["stepDependencies"] = []
    }
    let project = try await database.importProject(SharedProject(url))
    let again = try await database.exportProject(project.id, in: folder.appending(path: "again"))
    let steps = try #require(try records(of: again.url)["steps"] as? [[String: Any]])
    #expect(steps.compactMap { $0["completedAt"] as? String }.sorted() == times)
  }

  @Test func importsTheLargestValues() async throws {
    let shared = try await SharedProject.open(changed { records in
      records.edit("measurements") { $0["length"] = 1_000_000_000 }
      records.edit("steps") {
        $0["notes"] = String(repeating: "e\u{301}", count: 80_000)
        $0["title"] = String(repeating: "a", count: 80_000)
      }
    })
    _ = try await database.importProject(shared)
    #expect(shared.manifest.steps[0].notes.unicodeScalars.count == 100_000)
    #expect(shared.manifest.steps[0].title.count == 500)
  }

  @Test func keepsTextsThatLookLikeIDs() async throws {
    let text = "3f2504e0-4f89-11d3-9a0c-0305e82c3301"
    let url = try await changed { $0.edit("steps") { $0["notes"] = text } }
    #expect(try SharedProject(url).manifest.steps[0].notes == text)
  }

  @Test func refusesTooManyRecords() async throws {
    let url = try await changed { records in
      let step = (records["steps"] as? [[String: Any]] ?? [])[0]
      records["steps"] = (0...5000).map { _ in step.merging(["id": UUID().uuidString]) { $1 } }
    }
    try await refuses(url, with: .damaged)
  }

  @Test func importsManyPhotos() async throws {
    let url = try await changed { records in
      let photo = (records["photos"] as? [[String: Any]] ?? [])[0]
      records["photos"] = (0..<6000).map { _ in photo.merging(["id": UUID().uuidString]) { $1 } }
    }
    let project = try await database.importProject(SharedProject(url))
    #expect(try await database.read { try Photo.where { $0.projectID.eq(project.id) }.fetchCount($0) } == 6000)
  }

  @Test func readsAFileOnlyOnce() async throws {
    let url = try await changed { records in
      var files = records["files"] as? [[String: Any]] ?? []
      for index in files.indices { files[index]["path"] = "files/Offer.txt" }
      records["files"] = files
    }
    let shared = try SharedProject(url)
    #expect(shared.manifest.files.count == 1)
    #expect(shared.missingFileCount == sample.contents.count)
  }

  @Test func leavesOutWhatHasNoFile() async throws {
    let url = try await changed(files: { $0 = $0.filter { $0.key == "project.json" } })
    let shared = try SharedProject(url)
    #expect(shared.missingFileCount == sample.contents.count + 1)
    #expect(shared.byteCount == (try unzip(url))["project.json"]?.count)
    let project = try await database.importProject(shared)
    let manifest = try await database.read { try ProjectManifest(of: project, in: $0) }
    #expect(manifest.photos.isEmpty && manifest.plans.isEmpty && manifest.planPins.isEmpty && manifest.models.isEmpty)
    #expect(manifest.rooms.map(\.scanFileID) == [nil])
    #expect(manifest.purchases.map(\.imageFileID) == [nil])
    #expect(manifest.missingFileCount == 0)
    #expect(manifest.steps.count == SampleData.steps.count { $0.projectID == sample.project.id })
  }

  @Test func repairsWhatScreensCannotShow() async throws {
    let url = try await changed { records in
      records.edit("rooms") { room in
        var shape = room["shape"] as? [String: Any] ?? [:]
        shape["walls"] = Array((shape["walls"] as? [Any] ?? []).prefix(2))
        room["shape"] = shape
      }
      records.edit("plans") { $0["pageIndex"] = -1 }
      records.edit("purchases") { $0["link"] = "tel:112" }
    }
    let manifest = try SharedProject(url).manifest
    #expect(manifest.rooms[0].shape == nil)
    #expect(manifest.plans.count == 1)
    #expect(manifest.purchases[0].link == nil)

    let manyWalls = try await changed { records in
      records.edit("rooms") { room in
        var shape = room["shape"] as? [String: Any] ?? [:]
        let wall = (shape["walls"] as? [[String: Any]] ?? [])[0]
        shape["walls"] = (0...500).map { _ in wall.merging(["id": UUID().uuidString]) { $1 } }
        shape["openings"] = [Any]()
        room["shape"] = shape
      }
    }
    #expect(try SharedProject(manyWalls).manifest.rooms[0].shape == nil)
  }

  @Test func removesOpeningsWithoutAWall() async throws {
    let url = try await changed { records in
      records.edit("rooms") { room in
        var shape = room["shape"] as? [String: Any] ?? [:]
        let opening: [String: Any] = [
          "id": UUID().uuidString, "wallID": UUID().uuidString, "kind": "door", "offset": 0, "width": 1, "height": 1,
          "sillHeight": 0,
        ]
        shape["openings"] = (shape["openings"] as? [Any] ?? []) + [opening]
        room["shape"] = shape
      }
    }
    let manifest = try SharedProject(url).manifest
    #expect(manifest.rooms[0].shape?.openings.count == SampleData.livingRoom.shape?.openings.count)
  }

  @Test(arguments: [
    "NaN", "1e400", "1000000001", "-9223372036854775808", "18446744073709551616", "\"long\"", "null", "[]", "1.5",
  ])
  func refusesBadLengths(value: String) async throws {
    let url = try await changed(text: { $0.replacing(/"length" : \d+/, with: "\"length\" : \(value)", maxReplacements: 1) })
    try await refuses(url)
  }

  @Test(arguments: ["", "2026", "yesterday", "+99999-01-01T00:00:00.000Z", "2026-13-45T00:00:00.000Z"])
  func refusesBadDates(value: String) async throws {
    try await refuses(changed { records in records.edit("steps") { $0["completedAt"] = value } })
  }

  @Test func refusesRecordsThatDoNotBelongTogether() async throws {
    let other = SampleData.wardrobe.id.uuidString
    try await refuses(changed { records in records.edit("steps") { $0["projectID"] = other } }, with: .damaged)
    try await refuses(changed { records in records.edit("floorCoverings") { $0["roomID"] = other } }, with: .damaged)
    try await refuses(changed { records in records.edit("stepMeasurements") { $0["stepID"] = other } }, with: .damaged)
    try await refuses(changed { records in
      let steps = records["steps"] as? [Any] ?? []
      records["steps"] = steps + steps.prefix(1)
    })
  }

  @Test func saysWhyAFileIsRefused() async throws {
    let text = folder.appending(path: "text.zip")
    try Data("not a ZIP".utf8).write(to: text)
    try await refuses(text, with: .notAProject)
    try await refuses(folder.appending(path: "missing.zip"), with: .notAProject)
    try await refuses(pack([("photo.jpg", Data("photo".utf8))]), with: .notAProject)
    try await refuses(pack([("project.json", Data("{}".utf8))]), with: .notAProject)
    try await refuses(pack([("project.json", Data("[1]".utf8))]), with: .notAProject)
    try await refuses(pack([("project.json", Data(#"{"format": 1}"#.utf8))]), with: .damaged)
    try await refuses(pack([("project.json", Data(#"{"format": 2, "house": {}}"#.utf8))]), with: .madeByNewerVersion)
    try await refuses(pack([("project.json", Data(count: 20_000_001))]), with: .notAProject)
    let nested = String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000)
    try await refuses(pack([("project.json", Data(#"{"format": 1, "rooms": \#(nested)}"#.utf8))]))
  }

  @Test func ignoresPathsOutsideTheZIP() async throws {
    let secret = folder.appending(path: "secret.txt")
    try Data("secret".utf8).write(to: secret)
    let path = secret.path(percentEncoded: false)
    let url = try await changed { records in records.edit("files") { $0["path"] = path } }
    let shared = try SharedProject(url)
    #expect(shared.missingFileCount == 1)
    #expect(!shared.manifest.files.contains { $0.path == path })
  }

  @Test func readsFilesWithPathsThatLeadOutside() async throws {
    let url = try await changed { records in
      records.edit("files") { $0["path"] = "../../../escaped.txt" }
      records.edit("files") { $0["name"] = "../../../escaped.txt" }
    } files: { files in
      files["../../../escaped.txt"] = Data("escaped".utf8)
      files["/etc/escaped"] = Data("escaped".utf8)
    }
    let shared = try SharedProject(url)
    let id = try #require(shared.manifest.files.first { $0.path == "../../../escaped.txt" }?.id)
    _ = try await database.importProject(shared)
    let file = try #require(try await database.fileURL(for: id))
    #expect(file.standardized.path().contains("/StoredFiles/\(id.uuidString)/"))
    #expect(try Data(contentsOf: file) == Data("escaped".utf8))
    try FileManager.default.removeItem(at: file.deletingLastPathComponent())
  }

  @Test func refusesDamagedFiles() async throws {
    let photo = Data((0..<5000).map { UInt8(truncatingIfNeeded: $0 * 7) })
    let url = try await changed(files: { $0["photos/2026-12-23 Window wall.jpg"] = photo })
    var bytes = try Data(contentsOf: url)
    let position = try #require(bytes.range(of: photo)).lowerBound + 2500
    bytes[position] ^= 1
    try bytes.write(to: url)
    let shared = try SharedProject(url)
    let before = try await database.read(rows)
    await #expect(throws: ImportError.damaged) { try await database.importProject(shared) }
    #expect(try await database.read(rows) == before)
  }

  @Test func stopsWhenAFileIsLargerThanItSays() async throws {
    let name = "files/Offer.txt"
    let url = try await changed(files: { $0[name] = Data(count: 50_000_000) })
    var bytes = try Data(contentsOf: url)
    #expect(bytes.count < 100_000)
    let header = try #require(bytes.range(of: Data(name.utf8), options: .backwards)).lowerBound - 46
    #expect(bytes[header..<header + 4] == Data([0x50, 0x4B, 0x01, 0x02]))
    bytes.replaceSubrange(header + 24..<header + 28, with: [10, 0, 0, 0])
    try bytes.write(to: url)
    let shared = try SharedProject(url)
    #expect(shared.byteCount < 100_000)
    await #expect(throws: ImportError.damaged) { try await database.importProject(shared) }
  }

  @Test func refusesCutOffZIPs() async throws {
    let export = try await database.exportProject(sample.project.id, in: folder)
    let bytes = try Data(contentsOf: export.url)
    let url = folder.appending(path: "cut.zip")
    for count in stride(from: 0, to: bytes.count, by: 97) {
      try bytes.prefix(count).write(to: url)
      #expect(throws: ImportError.self) { try SharedProject(url) }
    }
  }

  @Test func givesTheSpaceBack() async throws {
    let path = folder.appending(path: "phone.db").path(percentEncoded: false)
    let phone = try DatabasePool(path: path)
    try appDatabase().backup(to: phone)
    let large = Data((0..<4_000_000).map { _ in UInt8.random(in: 0...255) })
    let shared = try await SharedProject.open(changed(files: { $0["files/Offer.txt"] = large }))
    _ = try await phone.importProject(shared)
    let log = try FileManager.default.attributesOfItem(atPath: path + "-wal")[.size] as? Int
    #expect(try #require(log) < 100_000)
  }

  @Test func saysWhenThereIsNoSpace() async throws {
    let large = Data((0..<4_000_000).map { _ in UInt8.random(in: 0...255) })
    let url = try await changed(files: { $0["files/Offer.txt"] = large })
    try await database.write { db in
      let pages = try Int.fetchOne(db, sql: "PRAGMA page_count") ?? 0
      try db.execute(sql: "PRAGMA max_page_count = \(pages + 100)")
    }
    try await refuses(url, with: .notEnoughSpace)
  }

  @Test func leavesNothingBehindWhenCancelled() async throws {
    let export = try await database.exportProject(sample.project.id, in: folder)
    let shared = try SharedProject(export.url)
    let before = try await database.read(rows)
    let (progress, report) = AsyncStream.makeStream(of: Double.self)
    let resume = DispatchSemaphore(value: 0)
    let task = Task { [database] in
      try await database.importProject(shared) {
        report.yield($0)
        resume.wait()
        resume.signal()
      }
    }
    for await _ in progress { break }
    task.cancel()
    resume.signal()
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try await database.read(rows) == before)
  }

  private func refuses(
    _ url: URL, with expected: ImportError? = nil, sourceLocation: SourceLocation = #_sourceLocation
  ) async throws {
    let before = try await database.read(rows)
    let error = await #expect(throws: (any Error).self, sourceLocation: sourceLocation) {
      try await database.importProject(SharedProject(url))
    }
    if let expected { #expect(error as? ImportError == expected, sourceLocation: sourceLocation) }
    #expect(try await database.read(rows) == before, sourceLocation: sourceLocation)
  }

  private func changed(
    _ edit: (inout [String: Any]) -> Void = { _ in }, files change: (inout [String: Data]) -> Void = { _ in }
  ) async throws -> URL {
    let export = try await database.exportProject(sample.project.id, in: folder.appending(path: "original"))
    var files = try unzip(export.url)
    var records = try records(of: export.url)
    edit(&records)
    files["project.json"] = try JSONSerialization.data(withJSONObject: records)
    change(&files)
    return try pack(files.map { ($0.key, $0.value) })
  }

  private func changed(text change: (String) -> String) async throws -> URL {
    let export = try await database.exportProject(sample.project.id, in: folder.appending(path: "original"))
    var files = try unzip(export.url)
    let text = String(decoding: files["project.json"] ?? Data(), as: UTF8.self)
    #expect(change(text) != text)
    files["project.json"] = Data(change(text).utf8)
    return try pack(files.map { ($0.key, $0.value) })
  }

  private func pack(_ files: [(String, Data)]) throws -> URL {
    let url = folder.appending(path: "\(UUID()).zip")
    let archive = try Archive(url: url, accessMode: .create)
    for (path, data) in files {
      try archive.addEntry(
        with: path, type: .file, uncompressedSize: Int64(data.count),
        compressionMethod: path.hasSuffix("jpg") ? .none : .deflate
      ) { data.subdata(in: Int($0)..<Int($0) + $1) }
    }
    return url
  }

  private func records(of url: URL) throws -> [String: Any] {
    let json = try #require(try unzip(url)["project.json"])
    return try #require(try JSONSerialization.jsonObject(with: json) as? [String: Any])
  }

  private func ids(in manifest: ProjectManifest) throws -> [UUID] {
    String(decoding: try manifest.encoded(), as: UTF8.self).split(separator: "\"").compactMap { UUID(uuidString: String($0)) }
  }

  private func withoutIDs(_ records: [String: Any]) throws -> [String: [String]] {
    try records.mapValues { value in
      try (value as? [Any] ?? [value]).map { record in
        let data = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys, .fragmentsAllowed])
        return String(decoding: data, as: UTF8.self).replacing(/[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}/, with: "ID")
      }
      .sorted()
    }
    .filter { $0.key != "exportedAt" }
  }

  private func rows(in db: Database) throws -> Set<String> {
    let tables = try String.fetchAll(db, sql: "SELECT name FROM sqlite_schema WHERE type = 'table'")
    return Set(try tables.flatMap { table in
      let columns = try String.fetchAll(db, sql: "SELECT 'quote(\"' || name || '\")' FROM pragma_table_info('\(table)')")
      return try String.fetchAll(db, sql: "SELECT \(columns.joined(separator: " || ',' || ")) FROM \"\(table)\"")
        .map { "\(table) \($0)" }
    })
  }
}

extension [String: Any] {
  fileprivate mutating func edit(_ list: String, _ change: (inout [String: Any]) -> Void) {
    var records = self[list] as? [[String: Any]] ?? []
    change(&records[0])
    self[list] = records
  }
}
