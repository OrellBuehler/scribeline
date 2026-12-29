import Foundation
import GRDB
import SQLiteData
import ScribelineCore

public struct Backup: Identifiable, Hashable, Sendable {
  static let fileExtension = "scribeline"

  public let url: URL
  public let madeAt: Date

  public var id: URL { url }
  public var device: String { folder.lastPathComponent }
  var folder: URL { url.deletingLastPathComponent() }

  public init?(url: URL) {
    guard url.pathExtension == Self.fileExtension,
      let seconds = TimeInterval(url.deletingPathExtension().lastPathComponent)
    else { return nil }
    self.url = url
    madeAt = Date(timeIntervalSince1970: seconds)
  }

  init(folder: URL, madeAt: Date) {
    let seconds = madeAt.timeIntervalSince1970.rounded(.down)
    self.madeAt = Date(timeIntervalSince1970: seconds)
    url = folder.appending(path: "\(Int(seconds)).\(Self.fileExtension)", directoryHint: .notDirectory)
  }

  public func projects() async throws -> [Project] {
    try await withCopy { copy in
      try await copy.read { db in try Project.order(by: \.name).fetchAll(db) }
    }
  }

  func withCopy<T: Sendable>(_ body: (DatabaseQueue) async throws -> T) async throws -> T {
    let file = URL.temporaryDirectory.appending(path: "\(UUID()).db", directoryHint: .notDirectory)
    defer { try? FileManager.default.removeItem(at: file) }
    try url.coordinatedRead { try FileManager.default.copyItem(at: $0, to: file) }
    let copy = try DatabaseQueue(path: file.path(percentEncoded: false))
    if try await copy.read(migrator.hasBeenSuperseded) { throw BackupError.madeByNewerVersion }
    try migrator.migrate(copy)
    let result = try await body(copy)
    try copy.close()
    return result
  }
}

public enum BackupError: Error {
  case madeByNewerVersion
}

extension DatabaseReader {
  @discardableResult
  public func makeBackup(in folder: URL, at date: Date = Date()) async throws -> Backup {
    let backup = Backup(folder: folder, madeAt: date)
    let contents = folder.contentsFolder
    try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)

    let file = URL.temporaryDirectory.appending(path: "\(UUID()).db", directoryHint: .notDirectory)
    defer { try? FileManager.default.removeItem(at: file) }
    let copy = try DatabaseQueue(path: file.path(percentEncoded: false))
    try migrator.migrate(copy)

    try await read { db in
      try copy.write { copy in
        for table in try RecordTable.all(in: db) {
          let rows = try Row.fetchCursor(db, sql: "SELECT * FROM \(table.name.quotedDatabaseIdentifier)")
          while let row = try rows.next() {
            try table.save(row, in: copy)
          }
        }
      }
      for id in try String.fetchAll(db, sql: #"SELECT "storedFileID" FROM "fileContents""#) {
        let url = contents.appending(path: id, directoryHint: .notDirectory)
        guard !url.existsInICloud else { continue }
        try Data
          .fetchOne(db, sql: #"SELECT "data" FROM "fileContents" WHERE "storedFileID" = ?"#, arguments: [id])?
          .write(to: url, options: .atomic)
      }
    }
    try copy.close()
    try FileManager.default.moveItem(at: file, to: backup.url)
    return backup
  }
}

extension DatabaseWriter {
  @discardableResult
  public func restore(_ projectIDs: [Project.ID], from backup: Backup) async throws -> Int {
    let projectIDs = Set(projectIDs.map { $0.uuidString.lowercased() })
    let contents = backup.folder.contentsFolder
    return try await backup.withCopy { copy in
      let fileIDs = try await copy.read { db in
        try RecordTable.keys(of: projectIDs, in: db)["storedFiles"] ?? []
      }
      let stored = try await read { db in
        Set(try String.fetchAll(db, sql: #"SELECT "storedFileID" FROM "fileContents""#))
      }
      for id in fileIDs.subtracting(stored) {
        let url = contents.appending(path: id, directoryHint: .notDirectory)
        if url.existsInICloud { try url.coordinatedRead { _ in } }
      }

      return try await write { db in
        try copy.read { copy in
          let tables = try RecordTable.all(in: db)
          let current = try RecordTable.keys(of: projectIDs, in: db)
          let saved = try RecordTable.keys(of: projectIDs, in: copy)
          for table in tables.reversed() {
            try table.delete(current[table.name, default: []].subtracting(saved[table.name, default: []]), in: db)
          }
          for table in tables {
            for row in try table.rows(saved[table.name, default: []], in: copy) {
              try table.save(row, in: db)
            }
          }
        }
        var missing = 0
        for id in fileIDs {
          let isStored = try Bool.fetchOne(
            db, sql: #"SELECT EXISTS (SELECT 1 FROM "fileContents" WHERE "storedFileID" = ?)"#, arguments: [id])
          if isStored == true { continue }
          let url = contents.appending(path: id, directoryHint: .notDirectory)
          guard url.existsInICloud else {
            missing += 1
            continue
          }
          try db.execute(
            sql: #"INSERT INTO "fileContents" ("storedFileID", "data") VALUES (?, ?)"#,
            arguments: [id, try Data(contentsOf: url)])
        }
        return missing
      }
    }
  }
}

extension Backup {
  public static func removeOld(in folder: URL, now: Date = Date()) async throws {
    let backups = try FileManager.default
      .contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
      .compactMap(Backup.init)
    let kept = kept(backups, now: now)
    guard kept.count < backups.count else { return }

    var used: Set<String> = []
    for backup in kept {
      used.formUnion(
        try await backup.withCopy { copy in
          try await copy.read { db in try String.fetchAll(db, sql: #"SELECT "id" FROM "storedFiles""#) }
        })
    }
    for backup in backups where !kept.contains(backup) {
      try FileManager.default.removeItem(at: backup.url)
    }
    for url in try FileManager.default.contentsOfDirectory(at: folder.contentsFolder, includingPropertiesForKeys: nil)
    where !used.contains(url.nameInICloud) {
      try FileManager.default.removeItem(at: url)
    }
  }

  static func kept(_ backups: [Backup], now: Date, calendar: Calendar = .current) -> Set<Backup> {
    let newestFirst = backups.sorted { $0.madeAt > $1.madeAt }
    var kept = Set(newestFirst.filter { now.timeIntervalSince($0.madeAt) < 2 * 86_400 })
    for (component, count) in [(Calendar.Component.day, 7), (.weekOfYear, 8)] {
      var periods: [Date] = []
      for backup in newestFirst {
        guard let period = calendar.dateInterval(of: component, for: backup.madeAt)?.start, !periods.contains(period)
        else { continue }
        periods.append(period)
        kept.insert(backup)
        if periods.count == count { break }
      }
    }
    return kept
  }
}

struct RecordTable {
  let name: String
  let key: String
  let columns: [String]
  let owner: (table: String, column: String)?

  static func all(in db: Database) throws -> [RecordTable] {
    let tables = try String.fetchAll(
      db,
      sql: """
        SELECT "name" FROM "sqlite_master" WHERE "type" = 'table'
        AND "name" NOT LIKE 'sqlite_%' AND "name" NOT IN ('grdb_migrations', 'fileContents')
        """
    )
    .map { name in
      RecordTable(
        name: name,
        key: try db.primaryKey(name).columns[0],
        columns: try db.columns(in: name).map(\.name),
        owner: try db.foreignKeys(on: name).first.map { ($0.destinationTable, $0.mapping[0].origin) }
      )
    }
    func owned(by owner: String?) -> [RecordTable] {
      tables.filter { $0.owner?.table == owner }.flatMap { [$0] + owned(by: $0.name) }
    }
    return owned(by: nil)
  }

  static func keys(of projectIDs: Set<String>, in db: Database) throws -> [String: Set<String>] {
    var keys: [String: Set<String>] = [:]
    for table in try all(in: db) {
      let owners = table.owner.map { keys[$0.table, default: []] } ?? projectIDs
      keys[table.name] = Set(
        try String.fetchAll(
          db,
          sql: """
            SELECT \(table.key.quotedDatabaseIdentifier) FROM \(table.name.quotedDatabaseIdentifier)
            WHERE \((table.owner?.column ?? table.key).quotedDatabaseIdentifier) IN (SELECT "value" FROM json_each(?))
            """,
          arguments: [try owners.json]))
    }
    return keys
  }

  func rows(_ keys: Set<String>, in db: Database) throws -> [Row] {
    try Row.fetchAll(
      db,
      sql: """
        SELECT * FROM \(name.quotedDatabaseIdentifier)
        WHERE \(key.quotedDatabaseIdentifier) IN (SELECT "value" FROM json_each(?))
        """,
      arguments: [try keys.json])
  }

  func delete(_ keys: Set<String>, in db: Database) throws {
    try db.execute(
      sql: """
        DELETE FROM \(name.quotedDatabaseIdentifier)
        WHERE \(key.quotedDatabaseIdentifier) IN (SELECT "value" FROM json_each(?))
        """,
      arguments: [try keys.json])
  }

  func save(_ row: Row, in db: Database) throws {
    let columns = columns.map(\.quotedDatabaseIdentifier)
    let updates = columns.map { "\($0) = excluded.\($0)" }.joined(separator: ", ")
    let changes = columns.map { "\(name.quotedDatabaseIdentifier).\($0) IS NOT excluded.\($0)" }.joined(separator: " OR ")
    try db.execute(
      sql: """
        INSERT INTO \(name.quotedDatabaseIdentifier) (\(columns.joined(separator: ", ")))
        VALUES (\(columns.map { _ in "?" }.joined(separator: ", ")))
        ON CONFLICT (\(key.quotedDatabaseIdentifier)) DO UPDATE SET \(updates) WHERE \(changes)
        """,
      arguments: StatementArguments(self.columns.map { row[$0] as DatabaseValue? }))
  }
}

extension Set<String> {
  fileprivate var json: String {
    get throws { String(decoding: try JSONEncoder().encode(self), as: UTF8.self) }
  }
}

extension URL {
  var contentsFolder: URL { appending(path: "Files", directoryHint: .isDirectory) }

  private var placeholder: URL {
    deletingLastPathComponent().appending(path: ".\(lastPathComponent).icloud", directoryHint: .notDirectory)
  }

  var existsInICloud: Bool {
    [self, placeholder].contains { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
  }

  var nameInICloud: String {
    pathExtension == "icloud" ? String(deletingPathExtension().lastPathComponent.dropFirst()) : lastPathComponent
  }

  func coordinatedRead(_ body: (URL) throws -> Void) throws {
    #if canImport(Darwin)
      var coordinationError: NSError?
      var result: Result<Void, any Error> = .success(())
      NSFileCoordinator().coordinate(readingItemAt: self, error: &coordinationError) { url in
        result = Result { try body(url) }
      }
      if let coordinationError { throw coordinationError }
      try result.get()
    #else
      try body(self)
    #endif
  }
}
