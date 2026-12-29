import Foundation
import ScribelineStore
import Testing

@testable import RoomPlanning

@Suite struct RoomPlanStoreTests {
  let database: any DatabaseWriter
  let room = Room(projectID: SampleData.floor.id, name: "Bedroom")

  init() throws {
    database = try appDatabase()
    try database.write { [room] db in
      try SampleData.insert(in: db)
      try Room.insert { room }.execute(db)
    }
  }

  func scan() throws -> RoomPlanState {
    let result = try ScanImporter.importScan(ScannedRoom(surfaces: ScanFixture.walls(ScanFixture.lShape)))
    return RoomPlanState(projectID: room.projectID, roomID: room.id, draft: result.shape, isScanned: true)
  }

  func rows(_ db: Database) throws -> [MeasuredLength] {
    try MeasuredLength.where { $0.roomID.eq(room.id) }.fetchAll(db)
  }

  @Test func savesAScanWithItsFiles() throws {
    let state = try scan()
    try database.write { db in
      try RoomPlanStore.create(state, scan: ScanFiles(scan: Data([1]), model: Data([2])), in: db)
      let saved = try #require(try Room.find(room.id).fetchOne(db))
      #expect(saved.shape == state.draft.shape)
      #expect(saved.scannedAt != nil)
      #expect(try StoredFile.data(for: #require(saved.scanFileID), in: db) == Data([1]))
      #expect(try StoredFile.data(for: #require(saved.scanModelFileID), in: db) == Data([2]))
      let loaded = try #require(try RoomPlanStore.load(room.id, in: db))
      #expect(loaded.isSame(as: state))
    }
  }

  @Test func savesEditsUndoAndNothingElse() throws {
    let state = try scan()
    try database.write { db in
      try RoomPlanStore.create(state, scan: nil, in: db)
      let other = MeasuredLength(projectID: room.projectID, roomID: room.id, label: "Niche", length: .meters(1), source: .tape)
      try MeasuredLength.insert { other }.execute(db)

      var next = state
      try next.confirm(.wallLength(state.draft.walls[0].id), .meters(2.1), source: .laser)
      try RoomPlanStore.save(next, replacing: state, in: db)
      #expect(try rows(db).count == state.measurements.count + 2)
      #expect(try #require(try RoomPlanStore.load(room.id, in: db)).isConfirmed(.wallLength(state.draft.walls[0].id)))

      let loaded = try #require(try RoomPlanStore.load(room.id, in: db))
      #expect(loaded.measurements.contains { $0.id == other.id })
      try RoomPlanStore.save(state, replacing: loaded, in: db)
      #expect(try rows(db).contains { $0.id == other.id })
      #expect(try rows(db).count == state.measurements.count + 1)
      #expect(try Room.find(room.id).fetchOne(db)?.shape == state.draft.shape)
    }
  }

  @Test func scanningAgainReplacesThePlanAndKeepsConfirmedValuesAsNotes() throws {
    var first = try scan()
    try first.confirm(.wallLength(first.draft.walls[0].id), .meters(2.1), source: .laser)
    let second = try scan()
    try database.write { db in
      try RoomPlanStore.create(first, scan: ScanFiles(scan: Data([1]), model: nil), in: db)
      try RoomPlanStore.create(second, scan: ScanFiles(scan: Data([2]), model: nil), in: db)
      let laser = try rows(db).filter { $0.source == .laser }
      #expect(laser.map(\.placement) == [nil])
      #expect(try rows(db).count == second.measurements.count + 1)
      #expect(try StoredFile.where { $0.name.eq("Room scan.json") }.fetchCount(db) == 1)
    }
  }

  @Test func confirmedLengthsFromOtherScreensCorrectTheRoom() throws {
    let state = try scan()
    let wall = state.draft.walls[0].id
    try database.write { db in
      try RoomPlanStore.create(state, scan: nil, in: db)
      let row = MeasuredLength(
        projectID: room.projectID, roomID: room.id, replacesID: state.current(.wallLength(wall))?.id,
        length: Length(roundingMillimeters: state.draft.length(of: 0) + 50), source: .laser, placement: .wallLength(wall)
      )
      try MeasuredLength.insert { row }.execute(db)
      try RoomPlanStore.applyNewMeasurements(in: db)
      let shape = try #require(try Room.find(room.id).fetchOne(db)?.shape)
      #expect(abs(shape.segment(wall)!.length.rawValue - row.length.rawValue) <= 2)
      #expect(try rows(db).count == state.measurements.count + 1)
      try RoomPlanStore.applyNewMeasurements(in: db)
      #expect(try Room.find(room.id).fetchOne(db)?.shape == shape)
    }
  }

  @Test func whatIsSavedIsWhatIsLoaded() throws {
    var generator = SeededGenerator(state: 3)
    for _ in 0..<15 {
      try database.write { db in
        try RoomPlanStore.create(try scan(), scan: nil, in: db)
        var state = try #require(try RoomPlanStore.load(room.id, in: db))
        var past = [state]
        for _ in 0..<12 {
          let old = state
          if past.count > 1, Int.random(in: 0..<5, using: &generator) == 0 {
            state = past.removeLast()
          } else {
            state.editSomething(using: &generator)
            past.append(old)
          }
          try RoomPlanStore.save(state, replacing: old, in: db)
          let loaded = try #require(try RoomPlanStore.refresh(room.id, in: db))
          let isSame = loaded.isSame(as: state)
          #expect(isSame)
        }
      }
    }
  }

  @Test func sampleRoomSurvivesUntouched() throws {
    try database.write { db in
      try RoomPlanStore.applyNewMeasurements(in: db)
      #expect(try Room.find(SampleData.livingRoom.id).fetchOne(db) == SampleData.livingRoom)
      let state = try #require(try RoomPlanStore.load(SampleData.livingRoom.id, in: db))
      #expect(state.isConfirmed(.wallLength(state.draft.walls[0].id)))
      #expect(state.draft.walls.flatMap(\.openings).count == 2)
    }
  }
}
