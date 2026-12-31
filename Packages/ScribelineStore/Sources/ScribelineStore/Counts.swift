import GRDB

extension DatabaseReader {
  public func recordCounts() async throws -> String {
    try await read { db in
      let counts = try RecordTable.all(in: db).compactMap { table in
        let count = try Int.fetchOne(db, sql: "SELECT count(*) FROM \(table.name.quotedDatabaseIdentifier)") ?? 0
        return count > 0 ? "\(table.name) \(count)" : nil
      }
      let size = try Int.fetchOne(db, sql: #"SELECT sum("byteCount") FROM "storedFiles""#) ?? 0
      return (counts + ["\(size) bytes in files"]).joined(separator: ", ")
    }
  }
}
