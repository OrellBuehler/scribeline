import Foundation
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
  import OSLog

  extension DependencyValues {
    public mutating func bootstrapDatabase(syncDelegate: (any SyncEngineDelegate)? = nil) throws {
      defaultDatabase = try appDatabase()
      do {
        defaultSyncEngine = try makeSyncEngine(for: defaultDatabase, delegate: syncDelegate)
      } catch where context == .live {
        Logger(subsystem: "ch.orellbuehler.scribeline", category: "Sync").error("iCloud sync is off: \(String(describing: error))")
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
      delegate: delegate
    )
  }
#endif
