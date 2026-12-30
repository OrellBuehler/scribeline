import Foundation
import SQLiteData
import ScribelineCore
import Testing

@testable import ScribelineStore

@Suite struct CloudSchemaTests {
  private let recordTypes = [
    recordType(Project.self),
    recordType(Room.self),
    recordType(Step.self),
    recordType(StepDependency.self),
    recordType(StepMeasurement.self),
    recordType(StoredFile.self),
    recordType(FileContent.self),
    recordType(Photo.self),
    recordType(MeasuredLength.self),
    recordType(Plan.self),
    recordType(PlanMarkup.self),
    recordType(PlanPin.self),
    recordType(ModelAsset.self),
    recordType(Part.self),
    recordType(Purchase.self),
    recordType(FloorCovering.self),
  ]

  @Test func coversEveryTable() throws {
    let tables = try appDatabase().read { try RecordTable.all(in: $0).map(\.name) + ["fileContents"] }
    #expect(Set(recordTypes.map(\.name)) == Set(tables))
  }

  @Test func schemaFileIsUpToDate() throws {
    let file = URL(filePath: #filePath).appending(path: "../../../../../Config/CloudKit.ckdb").standardized
    let schema = """
      DEFINE SCHEMA

          RECORD TYPE Users (
              roles LIST<INT64>,
              GRANT WRITE TO "_creator",
              GRANT READ TO "_world"
          );

      \(recordTypes.map(\.definition).joined(separator: "\n\n"))

      """
    if ProcessInfo.processInfo.environment["WRITE_CLOUDKIT_SCHEMA"] != nil {
      try schema.write(to: file, atomically: true, encoding: .utf8)
    }
    #expect(try String(contentsOf: file, encoding: .utf8) == schema)
  }
}

private struct RecordType {
  let name: String
  let definition: String
}

private func recordType<T: PrimaryKeyedTable>(_: T.Type) -> RecordType {
  let changed = "sqlitedata_icloud_userModificationTime"
  var fields = ["\(changed) ENCRYPTED INT64"]
  for column in T.TableColumns.writableColumns {
    func add<Root, Value>(_ column: some WritableTableColumnExpression<Root, Value>) {
      var type = FieldType()
      _ = try? Value(decoder: &type)
      fields.append(type.name == "ASSET" ? "\(column.name) ASSET" : "\(column.name) ENCRYPTED \(type.name)")
      if type.name == "ASSET" { fields.append("\(column.name)_hash ENCRYPTED BYTES") }
      fields.append("\(changed)_\(column.name) ENCRYPTED INT64")
    }
    add(column)
  }
  return RecordType(
    name: T.tableName,
    definition: """
          RECORD TYPE \(T.tableName) (
              \(fields.joined(separator: ",\n        "))
          );
      """)
}

private struct FieldType: QueryDecoder {
  var name = ""

  mutating func decode(_: [UInt8].Type) -> [UInt8]? { record("ASSET") }
  mutating func decode(_: Double.Type) -> Double? { record("DOUBLE") }
  mutating func decode(_: Int64.Type) -> Int64? { record("INT64") }
  mutating func decode(_: UInt64.Type) -> UInt64? { record("INT64") }
  mutating func decode(_: Int.Type) -> Int? { record("INT64") }
  mutating func decode(_: Bool.Type) -> Bool? { record("INT64") }
  mutating func decode(_: String.Type) -> String? { record("STRING") }
  mutating func decode(_: UUID.Type) -> UUID? { record("STRING") }
  mutating func decode(_: Date.Type) -> Date? { record("TIMESTAMP") }

  private mutating func record<T>(_ name: String) -> T? {
    self.name = name
    return nil
  }
}
