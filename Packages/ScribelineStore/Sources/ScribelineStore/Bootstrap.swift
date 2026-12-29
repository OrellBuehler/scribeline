import Foundation
import SQLiteData
import ScribelineCore

extension DependencyValues {
  public mutating func bootstrapDatabase() throws {
    defaultDatabase = try appDatabase()
    #if canImport(CloudKit)
      do {
        defaultSyncEngine = try makeSyncEngine(for: defaultDatabase)
      } catch where context == .live {
        print("iCloud sync is off: \(error)")
      }
    #endif
  }

  public mutating func bootstrapSampleDatabase() throws {
    try bootstrapDatabase()
    try defaultDatabase.write(SampleData.insert)
  }
}

#if canImport(CloudKit)
  func makeSyncEngine(for database: any DatabaseWriter) throws -> SyncEngine {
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
      FloorCovering.self
    )
  }
#endif
