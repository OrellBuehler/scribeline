import Foundation
import GRDB
import ScribelineStore
import Testing

@testable import ScribelineStore

@Suite struct BackupTests {
  let database: any DatabaseWriter
  let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
  let floor = SampleData.floor.id

  init() throws {
    database = try appDatabase()
    try database.write(SampleData.insert)
  }

  func contents(of database: any DatabaseReader) async throws -> [String: [[DatabaseValue]]] {
    try await database.read { db in
      var contents: [String: [[DatabaseValue]]] = [:]
      for table in try RecordTable.all(in: db) {
        contents[table.name] = try Row.fetchAll(db, sql: "SELECT * FROM \"\(table.name)\" ORDER BY 1").map { Array($0.databaseValues) }
      }
      contents["fileContents"] = try Row.fetchAll(db, sql: "SELECT * FROM fileContents ORDER BY 1").map { Array($0.databaseValues) }
      return contents
    }
  }

  @Test func coversEveryTable() async throws {
    try await database.read { db in
      let covered = Set(try RecordTable.all(in: db).map(\.name))
      let tables = try String.fetchSet(
        db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name <> 'grdb_migrations'")
      #expect(tables.subtracting(covered) == ["fileContents"])
    }
  }

  @Test func bringsBackADeletedProject() async throws {
    let photo = try await database.write { db in
      let file = try StoredFile.add(Data("photo".utf8), name: "photo.jpg", to: floor, in: db)
      let photo = Photo(projectID: floor, stepID: SampleData.steps[0].id, fileID: file.id)
      try Photo.insert { photo }.execute(db)
      return photo
    }
    let before = try await contents(of: database)
    let backup = try await database.makeBackup(in: folder)
    try await database.write { db in try Project.find(floor).delete().execute(db) }
    #expect(try await contents(of: database) != before)

    #expect(try await backup.projects().map(\.id).contains(floor))
    #expect(try await database.restore([floor], from: backup) == 0)
    #expect(try await contents(of: database) == before)
    let url = try #require(try await database.fileURL(for: photo.fileID))
    #expect(try Data(contentsOf: url) == Data("photo".utf8))
  }

  @Test func goesBackToTheSavedVersion() async throws {
    let file = try await database.write { db in
      let file = try StoredFile.add(Data("scan 1".utf8), name: "scan.json", to: floor, in: db)
      try Room.find(SampleData.livingRoom.id).update { $0.scanFileID = #bind(file.id) }.execute(db)
      return file
    }
    let before = try await contents(of: database)
    let backup = try await database.makeBackup(in: folder)
    try await database.write { db in
      let newScan = try StoredFile.add(Data("scan 2".utf8), name: "scan.json", to: floor, in: db)
      try Room.find(SampleData.livingRoom.id).update { $0.scanFileID = #bind(newScan.id) }.execute(db)
      try Project.find(floor).update { $0.name = "Renamed" }.execute(db)
      try Step.find(SampleData.steps[1].id).delete().execute(db)
      try Step.insert { Step(projectID: floor, title: "Added later") }.execute(db)
      #expect(try StoredFile.data(for: file.id, in: db) == nil)
    }
    try await database.restore([floor], from: backup)
    #expect(try await contents(of: database) == before)
  }

  @Test func keepsContentThatMovedToANewStep() async throws {
    let photo = try await database.write { db in
      let file = try StoredFile.add(Data("photo".utf8), name: "photo.jpg", to: floor, in: db)
      let photo = Photo(projectID: floor, fileID: file.id)
      try Photo.insert { photo }.execute(db)
      return photo
    }
    let before = try await contents(of: database)
    let backup = try await database.makeBackup(in: folder)
    try await database.write { db in
      let step = Step(projectID: floor, title: "Added later")
      try Step.insert { step }.execute(db)
      try Photo.find(photo.id).update { $0.stepID = #bind(step.id) }.execute(db)
    }
    try FileManager.default.removeItem(at: folder.contentsFolder)
    #expect(try await database.restore([floor], from: backup) == 0)
    #expect(try await contents(of: database) == before)
  }

  @Test func leavesOtherProjectsAlone() async throws {
    let backup = try await database.makeBackup(in: folder)
    try await database.write { db in
      try Project.find(SampleData.wardrobe.id).update { $0.name = "Changed since" }.execute(db)
      try Project.insert { Project(name: "New") }.execute(db)
      try Project.find(floor).delete().execute(db)
    }
    try await database.restore([floor], from: backup)
    let names = try await database.read { db in try Set(Project.select(\.name).fetchAll(db)) }
    #expect(names == [SampleData.floor.name, "Changed since", "New"])
  }

  @Test func countsFilesThatAreNotInTheBackup() async throws {
    let file = try await database.write { db in
      try StoredFile.add(Data("scan".utf8), name: "scan.json", to: floor, in: db)
    }
    let backup = try await database.makeBackup(in: folder)
    let stored = folder.contentsFolder.appending(path: file.id.uuidString.lowercased())
    let data = try Data(contentsOf: stored)
    try FileManager.default.removeItem(at: stored)
    try await database.write { db in try Project.find(floor).delete().execute(db) }
    #expect(try await database.restore([floor], from: backup) == 1)
    try data.write(to: stored)
    #expect(try await database.restore([floor], from: backup) == 0)
    #expect(try await database.read { db in try StoredFile.data(for: file.id, in: db) } == data)
  }

  @Test func removesOldBackupsAndTheirFiles() async throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let old = try await database.write { db in try StoredFile.add(Data("old".utf8), name: "old", to: floor, in: db) }
    let first = try await database.makeBackup(in: folder, at: now.addingTimeInterval(-100 * 86_400))
    let new = try await database.write { db in
      try StoredFile.find(old.id).delete().execute(db)
      return try StoredFile.add(Data("new".utf8), name: "new", to: floor, in: db)
    }
    for day in 0..<9 {
      try await database.makeBackup(in: folder, at: now.addingTimeInterval(Double(-day) * 7 * 86_400))
    }
    try await Backup.removeOld(in: folder, now: now)
    #expect(!FileManager.default.fileExists(atPath: first.url.path))
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.contentsFolder.path)
    #expect(files == [new.id.uuidString.lowercased()])
  }

  @Test func keepsFilesOfABackupThatIsNotDownloaded() async throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let file = try await database.write { db in try StoredFile.add(Data("a".utf8), name: "a", to: floor, in: db) }
    let old = try await database.makeBackup(in: folder, at: now.addingTimeInterval(-100 * 86_400))
    let kept = try await database.makeBackup(in: folder, at: now)
    try await database.write { db in try StoredFile.find(file.id).delete().execute(db) }
    for week in 1..<8 {
      try await database.makeBackup(in: folder, at: now.addingTimeInterval(Double(-week) * 7 * 86_400))
    }
    let placeholder = folder.appending(path: ".\(kept.url.lastPathComponent).icloud")
    try FileManager.default.moveItem(at: kept.url, to: placeholder)

    await #expect(throws: (any Error).self) { try await Backup.removeOld(in: folder, now: now) }
    #expect(FileManager.default.fileExists(atPath: old.url.path))
    try FileManager.default.moveItem(at: placeholder, to: kept.url)
    try await Backup.removeOld(in: folder, now: now)
    #expect(!FileManager.default.fileExists(atPath: old.url.path))
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.contentsFolder.path).count == 1)
  }

  @Test func keepsTheOpenBackup() async throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let oldest = try await database.makeBackup(in: folder, at: now.addingTimeInterval(-100 * 86_400))
    for week in 0..<8 {
      try await database.makeBackup(in: folder, at: now.addingTimeInterval(Double(-week) * 7 * 86_400))
    }
    try await Backup.removeOld(in: folder, keeping: oldest, now: now)
    #expect(try await oldest.projects().count == 2)
    try await Backup.removeOld(in: folder, now: now)
    #expect(!FileManager.default.fileExists(atPath: oldest.url.path))
  }

  @Test func keepsDaysAndWeeks() {
    var calendar = Calendar(identifier: .iso8601)
    calendar.timeZone = .gmt
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let backups = (0..<200).map { Backup(folder: folder, madeAt: now.addingTimeInterval(Double(-$0) * 43_200)) }
    let kept = Backup.kept(backups, now: now, calendar: calendar)
    #expect(kept.isSuperset(of: backups.prefix(4)))
    #expect(Set(kept.map { calendar.startOfDay(for: $0.madeAt) }).count >= 7 + 6)
    #expect(kept.count <= 4 + 7 + 8)
  }

  @Test func refusesABackupFromANewerVersion() async throws {
    let backup = try await database.makeBackup(in: folder)
    let copy = try DatabaseQueue(path: backup.url.path)
    try await copy.write { db in try db.execute(sql: "INSERT INTO grdb_migrations VALUES ('From the future')") }
    try copy.close()
    await #expect(throws: BackupError.madeByNewerVersion) { try await backup.projects() }
  }
  #if canImport(CloudKit)
    @Test func restoredRecordsSyncAgain() async throws {
      let syncEngine = try makeSyncEngine(for: database)
      let backup = try await database.makeBackup(in: folder)
      try await database.write { db in try Project.find(floor).delete().execute(db) }
      try await database.restore([floor], from: backup)
      let isDeleted = try await database.write { db in
        try Bool.fetchAll(
          db, sql: #"SELECT "_isDeleted" FROM "sqlitedata_icloud_metadata" WHERE "recordPrimaryKey" = ?"#,
          arguments: [floor.uuidString.lowercased()])
      }
      #expect(isDeleted == [false])
      #expect(!syncEngine.isRunning)
    }

    @Test func everythingGoesToANewAccount() async throws {
      let syncEngine = try makeSyncEngine(for: database)
      try await database.write { db in
        try Project.find(floor).update { $0.name = "Known to iCloud" }.execute(db)
        try db.execute(sql: #"DELETE FROM "sqlitedata_icloud_pendingRecordZoneChanges""#)
      }
      try await database.sendEverythingToNewAccount()
      let pending = try await database.write { db in
        try Int.fetchOne(db, sql: #"SELECT count(*) FROM "sqlitedata_icloud_pendingRecordZoneChanges""#)
      }
      let known = try await database.write { db in
        try Int.fetchOne(
          db, sql: #"SELECT count(*) FROM "sqlitedata_icloud_metadata" WHERE "hasLastKnownServerRecord""#)
      }
      #expect(pending == 1)
      #expect(known == 0)
      #expect(!syncEngine.isRunning)
    }
  #endif
}
