import Diagnostics
import Foundation
import GRDB
import SQLiteData
import ScribelineCore

extension DependencyValues {
  public mutating func bootstrapSampleDatabase() throws {
    let path = URL.temporaryDirectory.appending(path: "\(UUID()).db").path(percentEncoded: false)
    defaultDatabase = try appDatabase(path: path)
    try defaultDatabase.write(SampleData.insert)
  }
}

#if canImport(CloudKit)
  extension DependencyValues {
    public mutating func bootstrapDatabase(syncDelegate: (any SyncEngineDelegate)? = nil) throws -> Bool {
      defaultDatabase = try appDatabase()
      do {
        defaultSyncEngine = try makeSyncEngine(for: defaultDatabase, delegate: syncDelegate)
        return true
      } catch where context == .live {
        Log.iCloud.error("sync is not available", error)
        return false
      }
    }
  }

  func makeSyncEngine(
    for database: any DatabaseWriter,
    delegate: (any SyncEngineDelegate)? = nil
  ) throws -> SyncEngine {
    try SyncEngine(
      for: database,
      tables: Project.self,
      Room.self,
      Step.self,
      StepDependency.self,
      StepMeasurement.self,
      StoredFile.self,
      FileContent.self,
      Photo.self,
      MeasuredLength.self,
      Plan.self,
      PlanMarkup.self,
      PlanPin.self,
      ModelAsset.self,
      Part.self,
      Purchase.self,
      FloorCovering.self,
      startImmediately: false,
      delegate: delegate
    )
  }

  extension DatabaseReader {
    public func recordsNotInICloud() async throws -> String {
      try await read { db in
        try Row.fetchAll(
          db,
          sql: """
            SELECT "recordType", count(*) AS "count" FROM "sqlitedata_icloud_metadata"
            WHERE NOT "_isDeleted" AND "lastKnownServerRecord" IS NULL
            GROUP BY "recordType" ORDER BY "recordType"
            """
        )
        .map { "\($0["recordType"] as String) \($0["count"] as Int)" }
        .joined(separator: ", ")
      }
    }
  }

  extension DatabaseWriter {
    public func sendEverythingToNewAccount() async throws {
      try await Task.detached {
        try await self.write { db in
          try db.execute(
            sql: """
              DELETE FROM "sqlitedata_icloud_stateSerialization";
              DELETE FROM "sqlitedata_icloud_metadata" WHERE "_isDeleted";
              UPDATE "sqlitedata_icloud_metadata"
              SET "lastKnownServerRecord" = NULL, "_lastKnownServerRecordAllFields" = NULL;
              """)
        }
      }.value
    }
  }
#endif
