import Foundation
import ScribelineStore
import Testing

@testable import MeasurementInput

@Suite struct MeasurementSavingTests {
  let database: any DatabaseWriter
  let now = Date(timeIntervalSince1970: 1_799_000_000)
  let scanned = SampleData.measurements[1]

  init() throws {
    database = try appDatabase()
    try database.write(SampleData.insert)
  }

  @Test func confirmingAnEstimateKeepsTheOldValue() throws {
    var draft = MeasurementDraft(replacing: scanned, unit: .meters)
    draft.entry.text = "4.587"
    let all = try save(draft)
    #expect(all.count == 3)
    let newest = try #require(all.newest(from: scanned.id))
    #expect(newest.length == .meters(4.587))
    #expect(newest.status == .confirmed)
    #expect(newest.placement == scanned.placement)
    #expect(all.replaced(by: newest) == [scanned])
    #expect(!all.current.contains(scanned))
  }

  @Test func editingWritesEveryChangedField() throws {
    let original = SampleData.measurements[0]
    var draft = MeasurementDraft(editing: original, unit: .millimeters)
    draft.label = "Garden wall"
    draft.note = "Above the skirting board"
    draft.roomID = nil
    draft.entry.text = "5199"
    draft.source = .tape
    let saved = try #require(try save(draft).first { $0.id == original.id })
    #expect(saved == draft.measurement(at: now))
    #expect(saved.source == .tape)
    #expect(saved.deviceName == nil)
    #expect(saved.measuringEdge == nil)
    #expect(saved.placement == nil)
    #expect(saved.measuredAt == now)
  }

  @Test func editingLeavesUnknownValuesFromNewerVersionsAlone() throws {
    try database.write { db in
      try db.execute(sql: #"UPDATE "measuredLengths" SET "source" = 'hologram'"#)
    }
    let original = try #require(try database.read { try MeasuredLength.find(scanned.id).fetchOne($0) })
    var draft = MeasurementDraft(editing: original, unit: .millimeters)
    draft.note = "Behind the radiator"
    _ = try save(draft)
    let source = try database.read { db in
      try String.fetchOne(
        db,
        sql: #"SELECT "source" FROM "measuredLengths" WHERE "note" = 'Behind the radiator'"#
      )
    }
    #expect(source == "hologram")
  }

  @Test func aStepGetsItsMeasurement() throws {
    let item = SampleData.stepMeasurements[1]
    var draft = MeasurementDraft(projectID: SampleData.floor.id, label: item.label, unit: .millimeters)
    draft.entry.text = "87"
    try database.write { try draft.save(at: now, for: item.id, in: $0) }
    let linked = try database.read { try StepMeasurement.find(item.id).fetchOne($0)?.measurementID }
    #expect(linked == draft.id)
  }

  @Test func aNewPhotoIsStoredAndAttached() throws {
    var draft = MeasurementDraft(projectID: SampleData.floor.id, label: "Niche", unit: .millimeters)
    draft.entry.text = "600"
    let picture = NewPhoto(data: Data("picture".utf8), name: "niche.jpg")
    try database.write { try draft.save(at: now, with: picture, in: $0) }
    try database.read { db throws in
      let photoID = try #require(try MeasuredLength.find(draft.id).fetchOne(db)?.photoID)
      let photo = try #require(try Photo.find(photoID).fetchOne(db))
      #expect(photo.caption == "Niche")
      #expect(try StoredFile.data(for: photo.fileID, in: db) == picture.data)
    }
  }

  @Test func aConfirmedPhotoLengthStaysOnItsLine() throws {
    let estimate = MeasuredLength(
      projectID: SampleData.floor.id,
      roomID: scanned.roomID,
      photoID: UUID(),
      label: "Window sill",
      length: .meters(1.21),
      source: .lidarPhoto,
      placement: .pageLine(from: PagePoint(x: 10, y: 20), to: PagePoint(x: 300, y: 20))
    )
    try database.write { try MeasuredLength.insert { estimate }.execute($0) }
    var draft = MeasurementDraft(replacing: estimate, unit: .millimeters)
    #expect(!draft.canChooseRoom)
    #expect(!draft.canChoosePhoto)
    #expect(draft.canChoosePlan)
    draft.entry.text = "1204"
    let all = try save(draft)
    let confirmed = try #require(all.first { $0.id == draft.id })
    #expect(confirmed.replacesID == estimate.id)
    #expect(confirmed.photoID == estimate.photoID)
    #expect(confirmed.roomID == estimate.roomID)
    #expect(confirmed.label == estimate.label)
    #expect(confirmed.placement == estimate.placement)
    #expect(confirmed.source == .tape)
    #expect(!MeasurementDraft(editing: confirmed, unit: .millimeters).canChoosePhoto)
  }

  @Test func aPhotoCanJoinALengthOnAPlan() throws {
    let line = MeasurementPlacement.pageLine(from: PagePoint(x: 0, y: 0), to: PagePoint(x: 1, y: 1))
    let estimate = MeasuredLength(
      projectID: SampleData.floor.id, planID: UUID(), length: .meters(2), source: .plan, placement: line
    )
    var draft = MeasurementDraft(replacing: estimate, unit: .meters)
    #expect(!draft.canChoosePlan)
    #expect(draft.canChoosePhoto)
    draft.entry.text = "2.01"
    draft.photoID = UUID()
    #expect(draft.measurement(at: now)?.placement == line)
    let picture = NewPhoto(data: Data("picture".utf8), name: "tape.jpg")
    try database.write { try draft.save(at: now, with: picture, in: $0) }
    let saved = try database.read { try MeasuredLength.find(draft.id).fetchOne($0) }
    #expect(saved?.placement == line)
    #expect(saved?.planID == estimate.planID)
  }

  @Test func nothingIsSavedWithoutALength() throws {
    let draft = MeasurementDraft(projectID: SampleData.floor.id, unit: .millimeters)
    let picture = NewPhoto(data: Data("picture".utf8), name: "niche.jpg")
    try database.write { try draft.save(at: now, with: picture, in: $0) }
    try database.read { db throws in
      #expect(try MeasuredLength.fetchCount(db) == SampleData.measurements.count)
      #expect(try Photo.fetchCount(db) == 0)
    }
  }

  private func save(_ draft: MeasurementDraft) throws -> [MeasuredLength] {
    try database.write { db in
      try draft.save(at: now, in: db)
      return try MeasuredLength.fetchAll(db)
    }
  }
}
