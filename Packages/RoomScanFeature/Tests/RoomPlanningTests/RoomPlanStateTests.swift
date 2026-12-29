import Foundation
import ScribelineStore
import Testing

@testable import RoomPlanning

@Suite struct RoomPlanStateTests {
  func scanned(_ corners: [Vec2] = ScanFixture.rectangle) throws -> RoomPlanState {
    let result = try ScanImporter.importScan(ScannedRoom(surfaces: ScanFixture.walls(corners)))
    return RoomPlanState(projectID: UUID(), roomID: UUID(), draft: result.shape, isScanned: true)
  }

  @Test func scanStoresEstimatesForEveryWallAndTheCeiling() throws {
    let state = try scanned()
    #expect(state.measurements.count == 5)
    #expect(state.measurements.allSatisfy { $0.source == .scan && $0.status == .estimated })
    #expect(state.current(.ceilingHeight)?.length == .meters(2.5))
    #expect(state.nextToMeasure == .wallLength(state.draft.walls[0].id))
  }

  @Test func confirmingAWallKeepsTheScanValueAndAdjustsTheOppositeEstimate() throws {
    var state = try scanned()
    let i = try #require(state.draft.walls.indices.first { state.draft.length(of: $0) > 3500 })
    let wall = state.draft.walls[i].id
    let opposite = state.draft.walls[(i + 2) % 4].id
    let scan = try #require(state.current(.wallLength(wall)))
    try state.confirm(.wallLength(wall), .millimeters(3920.5), source: .laser, deviceName: "GLM")
    let row = try #require(state.current(.wallLength(wall)))
    #expect(row.length == .millimeters(3920.5))
    #expect(row.replacesID == scan.id)
    #expect(state.measurements.first { $0.id == scan.id }?.length == scan.length)
    #expect(state.current(.wallLength(opposite))?.length == .millimeters(3920.5))
    #expect(state.current(.wallLength(opposite))?.source == .scan)
    #expect(state.isConfirmed(.wallLength(wall)) && !state.isConfirmed(.wallLength(opposite)))
    #expect(abs(state.draft.length(of: i) - 3920.5) < 1e-6)

    state.dropConfirmation(.wallLength(wall))
    #expect(state.current(.wallLength(wall))?.id == scan.id)
    #expect(state.draft.walls[i].confirmedLength == nil)
  }

  @Test func measuringEveryWallClosesTheRoom() throws {
    var state = try scanned(ScanFixture.lShape)
    var steps = 0
    while let next = state.nextToMeasure, steps < 20 {
      let value = try #require(state.draft.value(of: next))
      try state.confirm(next, .millimeters((value * 0.99).rounded()), source: .tape)
      steps += 1
    }
    #expect(steps == 7)
    #expect(state.draft.isConfirmed)
    #expect(state.isConfirmed(.ceilingHeight))
    for i in state.draft.walls.indices {
      let row = try #require(state.current(.wallLength(state.draft.walls[i].id)))
      #expect(abs(state.draft.length(of: i) - row.length.millimeters) < 0.2)
    }
  }

  @Test func impossibleMeasurementLeavesTheStateAlone() throws {
    var state = try scanned()
    for wall in state.draft.walls.dropFirst() {
      let value = try #require(state.draft.value(of: .wallLength(wall.id)))
      try state.confirm(.wallLength(wall.id), .millimeters(value), source: .tape)
    }
    let before = state
    #expect(throws: RoomEditError.self) {
      try state.confirm(.wallLength(state.draft.walls[0].id), .meters(40), source: .tape)
    }
    #expect(state == before)
  }

  @Test func measurementsFromOtherScreensAreAppliedOnLoading() throws {
    let state = try scanned()
    let room = Room(id: state.roomID, projectID: state.projectID, name: "Room", shape: state.draft.shape, scannedAt: Date())
    let i = try #require(state.draft.walls.indices.first { state.draft.length(of: $0) > 3500 })
    let wall = state.draft.walls[i].id
    var rows = state.measurements
    rows.append(MeasuredLength(
      projectID: state.projectID, roomID: state.roomID, replacesID: state.current(.wallLength(wall))?.id,
      length: .meters(3.9), source: .laser, placement: .wallLength(wall)
    ))
    let loaded = try #require(RoomPlanState(room: room, measurements: rows))
    #expect(abs(loaded.draft.length(of: i) - 3900) < 1e-6)
    #expect(loaded.isConfirmed(.wallLength(wall)))
    #expect(loaded.conflicts.isEmpty)
    #expect(loaded.measurements.count == rows.count)
  }

  @Test func conflictingMeasurementsAreReportedAndTheRestStillCounts() throws {
    let state = try scanned()
    let room = Room(id: state.roomID, projectID: state.projectID, name: "Room", shape: state.draft.shape)
    let lengths: [Double] = [4, 3, 40, 3]
    let order = state.draft.walls.indices.first { state.draft.length(of: $0) > 3500 }!
    let rows = lengths.enumerated().map { n, meters in
      MeasuredLength(
        projectID: state.projectID, roomID: state.roomID, length: .meters(meters), source: .tape,
        placement: .wallLength(state.draft.walls[(order + n) % 4].id), measuredAt: Date(timeIntervalSince1970: Double(n))
      )
    }
    let loaded = try #require(RoomPlanState(room: room, measurements: rows))
    #expect(loaded.conflicts.count == 1)
    #expect(loaded.measurements.count == 4)
    #expect(loaded.measurements.allSatisfy { $0.placement != nil })
    let bad = try #require(loaded.conflicts.keys.first)
    #expect(!loaded.isConfirmed(bad))
    #expect(loaded.displayed(bad)?.status == .estimated)
  }

  @Test func reloadingWhatWasSavedChangesNothing() throws {
    var generator = SeededGenerator(state: 11)
    for _ in 0..<300 {
      let corners = ScanFixture.lShape.map {
        $0 + Vec2(Double.random(in: -60...60, using: &generator), Double.random(in: -60...60, using: &generator))
      }
      var state = try scanned(corners)
      for wall in state.draft.walls where Bool.random(using: &generator) {
        let value = state.draft.value(of: .wallLength(wall.id))! + Double.random(in: -30...30, using: &generator)
        _ = try? state.confirm(.wallLength(wall.id), Length(roundingMillimeters: value), source: .tape)
      }
      let room = Room(
        id: state.roomID, projectID: state.projectID, name: "", shape: state.draft.shape, scannedAt: Date()
      )
      let loaded = try #require(RoomPlanState(room: room, measurements: state.measurements))
      #expect(loaded.isSame(as: state))
      #expect(loaded.conflicts.isEmpty)
    }
  }

  @Test func conflictsSettleAfterOnePass() throws {
    var state = try scanned(ScanFixture.lShape.map { $0.rotated(by: 0.3) })
    let bad = state.draft.walls[2].id
    var rows = state.measurements
    for wall in state.draft.walls {
      let value = state.draft.value(of: .wallLength(wall.id))! + (wall.id == bad ? 30_000 : 17)
      rows.append(MeasuredLength(
        projectID: state.projectID, roomID: state.roomID, length: Length(roundingMillimeters: value), source: .tape,
        placement: .wallLength(wall.id)
      ))
    }
    var room = Room(id: state.roomID, projectID: state.projectID, name: "", shape: state.draft.shape)
    state = try #require(RoomPlanState(room: room, measurements: rows))
    #expect(state.conflicts.keys.contains(.wallLength(bad)))
    for _ in 0..<3 {
      room.shape = state.draft.shape
      let again = try #require(RoomPlanState(room: room, measurements: state.measurements))
      #expect(again.isSame(as: state))
      state = again
    }
  }

  @Test func splittingAConfirmedWallKeepsTheMeasurementButDetachesIt() throws {
    var state = try scanned()
    let wall = state.draft.walls[0].id
    try state.confirm(.wallLength(wall), .millimeters(state.draft.length(of: 0)), source: .tape)
    try state.edit { draft throws(RoomEditError) in try draft.split(wall: 0, at: 1000) }
    #expect(state.measurements.filter { $0.source == .tape }.map(\.placement) == [nil])
    #expect(state.current(.wallLength(wall))?.status == .estimated)
    #expect(state.current(.wallLength(wall))?.length == .meters(1))
    #expect(state.placements.count == 6)
    #expect(Set(state.measurements.compactMap(\.placement)).count == 6)
  }

  @Test func draggedWallsAreNoLongerCalledAScan() throws {
    var state = try scanned()
    try state.edit { $0 = $0.moving(wall: 1, by: -200)! }
    let changed = state.measurements.filter { $0.source == .other }
    #expect(changed.count == 2)
    #expect(state.measurements.filter { $0.source == .scan }.count == 3)
  }

  @Test func openingsAreMeasuredToo() throws {
    var state = try scanned()
    let door = try #require(state.draft.newOpening(.door, on: 0))
    try state.edit { draft throws(RoomEditError) in try draft.put(door, on: 0) }
    #expect(state.current(.openingWidth(door.id))?.source == .other)
    try state.confirm(.openingWidth(door.id), .millimeters(862), source: .laser)
    #expect(state.draft.opening(door.id)?.opening.width == 862)
    #expect(state.draft.opening(door.id)?.opening.confirmed == [.width])
    let center = state.draft.opening(door.id)!.opening.offset + 431
    #expect(abs(center - (door.offset + door.width / 2)) < 1e-6)
    try state.edit { $0.remove(opening: door.id) }
    #expect(state.measurements.filter { $0.source == .laser }.map(\.placement) == [nil])
    #expect(!state.measurements.contains { $0.placement == .openingWidth(door.id) })
  }

  @Test func lowWallsKeepTheirOwnHeight() throws {
    var surfaces = ScanFixture.walls(ScanFixture.rectangle)
    surfaces[0] = ScanFixture.surface(.wall, from: Vec2(0, 0), to: Vec2(4000, 0), height: 1200)
    surfaces[1] = ScanFixture.surface(.wall, from: Vec2(4000, 0), to: Vec2(4000, 3000), height: 2480)
    let result = try ScanImporter.importScan(ScannedRoom(surfaces: surfaces))
    var state = RoomPlanState(projectID: UUID(), roomID: UUID(), draft: result.shape, isScanned: true)
    try state.confirm(.ceilingHeight, .meters(2.45), source: .tape)
    let heights = Dictionary(uniqueKeysWithValues: state.draft.walls.map { ($0.id, $0.startHeight) })
    #expect(heights[surfaces[0].id].map { abs($0 - 1200) < 1 } == true)
    #expect(heights[surfaces[1].id] == 2450)
    #expect(heights[surfaces[2].id] == 2450)
  }

  @Test func typedLengthsOfADrawnRoomAreConfirmed() throws {
    let state = RoomPlanState(
      projectID: UUID(), roomID: UUID(), draft: .rectangle(width: 4000, depth: 3000, height: 2500), isScanned: false
    )
    #expect(state.measurements.filter { $0.source == .tape }.map(\.length) == [.meters(4), .meters(3)])
    #expect(state.measurements.filter { $0.source == .other }.count == 3)
    #expect(state.measurements.first { $0.source == .tape }?.label == PlanLabels.text(
      for: .wallLength(state.draft.walls[0].id), in: state.draft
    ))
  }

  @Test func wallLetters() {
    #expect([0, 25, 26, 51, 52].map(PlanLabels.letter) == ["A", "Z", "AA", "AZ", "BA"])
  }
}
