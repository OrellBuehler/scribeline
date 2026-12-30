import Foundation
import ScribelineStore
import Testing

@testable import RoomPlanning

@Suite struct RoomPlanStateTests {
  func scanned(_ corners: [Vec2] = ScanFixture.rectangle) throws -> RoomPlanState {
    let result = try ScanImporter.importScan(ScannedRoom(surfaces: ScanFixture.walls(corners)))
    return RoomPlanState(projectID: UUID(), roomID: UUID(), draft: result.shape, isScanned: true)
  }

  func drawn(_ draft: RoomDraft) -> RoomPlanState {
    RoomPlanState(projectID: UUID(), roomID: UUID(), draft: draft, isScanned: true)
  }

  func reloaded(_ state: RoomPlanState, rows: [MeasuredLength]? = nil) throws -> RoomPlanState {
    let room = Room(
      id: state.roomID, projectID: state.projectID, name: "", shape: state.draft.shape, scannedAt: Date()
    )
    return try #require(RoomPlanState(room: room, measurements: rows ?? state.measurements))
  }

  func row(_ state: RoomPlanState, _ placement: MeasurementPlacement, _ millimeters: Double, _ source: MeasurementSource, at time: Double = 0) -> MeasuredLength {
    MeasuredLength(
      projectID: state.projectID, roomID: state.roomID, length: .millimeters(millimeters), source: source,
      placement: placement, measuredAt: Date(timeIntervalSinceNow: 60 + time)
    )
  }

  func expectHonest(_ state: RoomPlanState, _ step: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
    for placement in state.placements where state.isConfirmed(placement) {
      let shown = try #require(state.displayed(placement)).length.millimeters
      let drawn = try #require(state.value(of: placement))
      #expect(abs(shown - drawn) < 0.5, "\(step) \(placement)", sourceLocation: sourceLocation)
    }
    let isStable = try reloaded(state).isSame(as: state)
    #expect(isStable, "\(step)", sourceLocation: sourceLocation)
    let overlaps = state.draft.walls.contains { $0.openings.overlap }
    #expect(!overlaps, "\(step)", sourceLocation: sourceLocation)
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

    let undone = try reloaded(state, rows: state.measurements.filter { $0.id != row.id })
    #expect(undone.current(.wallLength(wall))?.source == .scan)
    #expect(undone.draft.walls[i].confirmedLength == nil)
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

  @Test func halvesOfALowWallStayLow() throws {
    var draft = RoomDraft(corners: ScanFixture.rectangle, height: 2500)
    draft.walls[0] = WallDraft(height: 1200)
    var state = drawn(draft)
    try state.confirm(.ceilingHeight, .meters(2.45), source: .tape)
    try state.edit { draft throws(RoomEditError) in try draft.split(wall: 0, at: 2000) }
    #expect(!state.usesCeilingHeight(state.draft.walls[1]))
    #expect(try reloaded(state).draft.walls.map(\.startHeight) == [1200, 1200, 2450, 2450, 2450])
    try expectHonest(state, "split")
  }

  @Test func theLevelHalfOfASlopedWallKeepsItsHeight() throws {
    var draft = RoomDraft(corners: ScanFixture.rectangle, height: 2500)
    draft.walls[0] = WallDraft(startHeight: 2500, endHeight: 1500, heightBreaks: [Vec2(2000, 1500)])
    var state = drawn(draft)
    try state.edit { draft throws(RoomEditError) in try draft.split(wall: 0, at: 2000) }
    let half = state.draft.walls[1].id
    #expect(state.displayed(.wallStartHeight(half))?.length == .meters(1.5))
    #expect(state.displayed(.ceilingHeight)?.length == .meters(2.5))
    try expectHonest(state, "split")
  }

  @Test func confirmedHeightsLeaveACornerThatMoved() throws {
    var draft = RoomDraft(corners: ScanFixture.rectangle, height: 2500)
    draft.walls[0].startHeight = 1500
    var state = drawn(draft)
    let wall = state.draft.walls[0].id
    try state.confirm(.wallEndHeight(wall), .meters(2.5), source: .laser)
    try state.edit { draft throws(RoomEditError) in try draft.split(wall: 0, at: 2000) }
    #expect(!state.isConfirmed(.wallEndHeight(wall)))
    #expect(state.displayed(.wallEndHeight(wall))?.length == .meters(2))
    #expect(state.measurements.filter { $0.source == .laser }.map(\.placement) == [nil])
    try expectHonest(state, "split")
  }

  @Test func cutOpeningsAreNoLongerConfirmed() throws {
    var state = drawn(RoomDraft(corners: ScanFixture.lShape, height: 2500))
    let door = OpeningDraft(kind: .door, offset: 500, width: 900, height: 2000, sill: 0)
    try state.edit { draft throws(RoomEditError) in try draft.put(door, on: 1) }
    try state.confirm(.openingOffset(door.id), .millimeters(500), source: .tape)
    try state.confirm(.openingWidth(door.id), .millimeters(900), source: .tape)
    var merged = state
    try merged.edit { draft throws(RoomEditError) in try draft.remove(corner: 2) }
    #expect(merged.draft.opening(door.id)?.opening.offset == 500)
    try expectHonest(merged, "merge")
    try state.edit { draft throws(RoomEditError) in try draft.split(wall: 1, at: 1000) }
    #expect(!state.isConfirmed(.openingWidth(door.id)))
    try expectHonest(state, "split")
  }

  @Test func aConflictingValueNeverMovesToAnotherCorner() throws {
    var state = drawn(RoomDraft(corners: ScanFixture.lShape, height: 2500))
    let door = OpeningDraft(kind: .door, offset: 200, width: 900, height: 2000, sill: 0)
    try state.edit { draft throws(RoomEditError) in try draft.put(door, on: 1) }
    let offset = MeasurementPlacement.openingOffset(door.id)
    state = try reloaded(state, rows: state.measurements + [row(state, offset, 1400, .tape)])
    #expect(state.conflicts.keys.contains(offset))
    try state.edit { draft throws(RoomEditError) in try draft.remove(corner: 1) }
    #expect(state.conflicts.isEmpty && !state.isConfirmed(offset))
    #expect(state.measurements.filter { $0.source == .tape }.map(\.placement) == [nil])
    try expectHonest(state, "merge")
  }

  @Test func aConflictingHeightDoesNotMoveToANewCorner() throws {
    var draft = RoomDraft(corners: ScanFixture.rectangle, height: 2500)
    draft.walls[0].startHeight = 2400
    var state = drawn(draft)
    let wall = state.draft.walls[0].id
    let door = OpeningDraft(kind: .door, offset: 2900, width: 900, height: 2200, sill: 0)
    try state.edit { draft throws(RoomEditError) in try draft.put(door, on: 0) }
    try state.confirm(.openingHeight(door.id), .meters(2.2), source: .tape)
    state = try reloaded(state, rows: state.measurements + [row(state, .wallEndHeight(wall), 2100, .laser)])
    #expect(state.conflicts.keys.contains(.wallEndHeight(wall)))
    try state.edit { draft throws(RoomEditError) in try draft.split(wall: 0, at: 2000) }
    #expect(!state.isConfirmed(.wallEndHeight(wall)))
    #expect(state.displayed(.wallEndHeight(wall))?.length == .meters(2.45))
    #expect(state.isConfirmed(.openingHeight(door.id)))
    try expectHonest(state, "split")
  }

  @Test func valuesStayWhereTheyWereMeasured() throws {
    for seed in 0..<60 {
      var generator = SeededGenerator(state: UInt64(1000 + seed))
      var state = drawn(RoomDraft(corners: ScanFixture.lShape, height: 2500))
      var anchors: [UUID: [UUID]] = [:]
      for _ in 0..<12 {
        state.editSomething(using: &generator)
        let openings = state.draft.walls.flatMap(\.openings).map { MeasurementPlacement.openingOffset($0.id) }
        let placement = (state.placements + openings).randomElement(using: &generator)!
        let value = state.value(of: placement)! + Double.random(in: -1500...1500, using: &generator)
        if value > 0 {
          state = try reloaded(state, rows: state.measurements + [row(state, placement, value.rounded(), .tape)])
        }
        for row in state.measurements where row.status == .confirmed {
          guard let placement = row.placement else { continue }
          let anchor = state.draft.anchor(of: placement)
          #expect(anchors[row.id, default: anchor] == anchor)
          anchors[row.id] = anchor
        }
        try expectHonest(state, "random")
      }
    }
  }

  @Test func importedNonsenseDoesNotCrash() throws {
    let state = try scanned()
    let extremes = [Int.min, Int.min + 1, -1, 0, 1, Int.max - 1, Int.max]
    for value in extremes {
      let length = Length(rawValue: value)
      var rows = state.measurements
      for i in rows.indices { rows[i].length = length }
      let placements: [MeasurementPlacement] = [
        .ceilingHeight, .wallLength(state.draft.walls[0].id), .wallEndHeight(state.draft.walls[1].id),
      ]
      let taped = placements.map { placement in
        var row = row(state, placement, 0, .tape)
        row.length = length
        return row
      }
      let loaded = try reloaded(state, rows: rows + taped)
      #expect(Set(loaded.conflicts.keys) == Set(placements))
      #expect(loaded.draft.isClose(to: state.draft))
      _ = loaded.isSame(as: state)
      try expectHonest(loaded, "\(value)")

      var shape = state.draft.shape
      shape.walls[1].start.x = length
      _ = RoomDraft(shape: shape)
      shape.walls[1].startHeight = length
      shape.walls[2].heightBreaks = [WallHeight(offset: length, height: length)]
      if abs(Double(value)) > 1 { #expect(RoomDraft(shape: shape) == nil) }
    }
    let far = try reloaded(state, rows: state.measurements + [row(state, .wallLength(state.draft.walls[0].id), 999_000, .tape)])
    #expect(far.conflicts.isEmpty)
    #expect(RoomDraft(shape: far.draft.shape) != nil)
    var shape = state.draft.shape
    shape.walls = Array(repeating: shape.walls, count: 400).flatMap(\.self)
    #expect(RoomDraft(shape: shape) == nil)
    shape = state.draft.shape
    shape.walls[0].heightBreaks = Array(repeating: WallHeight(offset: .meters(1), height: .meters(2)), count: 2000)
    #expect(RoomDraft(shape: shape) == nil)
    shape = state.draft.shape
    shape.walls[1].start = shape.walls[0].start
    #expect(RoomDraft(shape: shape) == nil)
  }

  @Test func roomsStopGrowingBeforeTheyCannotBeLoaded() throws {
    var state = drawn(.rectangle(width: 90_000, depth: 3000, height: 2400))
    #expect(throws: RoomEditError.tooMany) {
      for wall in 0..<RoomDraft.mostWalls {
        try state.edit { draft throws(RoomEditError) in try draft.split(wall: wall, at: 100) }
      }
    }
    #expect(state.draft.walls.count == RoomDraft.mostWalls)
    #expect(RoomDraft(shape: state.draft.shape) != nil)
  }

  @Test func circlesOfRemovedEstimatesEnd() throws {
    let state = try scanned()
    func scan(_ id: UUID, replaces: UUID?, on placement: MeasurementPlacement) -> MeasuredLength {
      MeasuredLength(
        id: id, projectID: state.projectID, roomID: state.roomID, replacesID: replaces, length: .meters(1),
        source: .scan, placement: placement
      )
    }
    let (a, b, c, d) = (UUID(), UUID(), UUID(), UUID())
    let rows = [
      scan(a, replaces: a, on: .wallLength(UUID())),
      scan(b, replaces: c, on: .wallLength(UUID())),
      scan(c, replaces: b, on: .wallLength(UUID())),
      scan(c, replaces: a, on: .wallLength(UUID())),
      scan(d, replaces: b, on: .ceilingHeight),
    ]
    let loaded = try reloaded(state, rows: state.measurements + rows)
    #expect(loaded.measurements.count == state.measurements.count + 1)
    #expect(loaded.measurements.first { $0.id == d }?.replacesID == nil)
  }

  @Test func confirmedValuesStayTrueThroughAnyEdit() throws {
    for seed in 0..<60 {
      var generator = SeededGenerator(state: UInt64(seed))
      var draft = RoomDraft(corners: ScanFixture.lShape, height: 2500)
      for i in draft.walls.indices where Int.random(in: 0..<4, using: &generator) == 0 {
        draft.walls[i].startHeight = Double.random(in: 1200...2500, using: &generator).rounded()
        if Bool.random(using: &generator) { draft.walls[i].endHeight = draft.walls[i].startHeight }
      }
      var state = drawn(draft)
      for _ in 0..<12 {
        state.editSomething(using: &generator)
        try expectHonest(state, "random")
      }
    }
  }

  @Test func aCeilingThatDoesNotFitChangesNoWall() throws {
    var state = drawn(RoomDraft(corners: ScanFixture.rectangle, height: 2500))
    let window = OpeningDraft(kind: .window, offset: 500, width: 900, height: 1000, sill: 900)
    try state.edit { draft throws(RoomEditError) in try draft.put(window, on: 2) }
    try state.confirm(.openingSillHeight(window.id), .millimeters(900), source: .tape)
    let loaded = try reloaded(state, rows: state.measurements + [row(state, .ceilingHeight, 900, .tape)])
    #expect(loaded.conflicts.keys.contains(.ceilingHeight))
    #expect(loaded.draft == state.draft)
  }

  @Test func theOrderOfMeasuringDoesNotMatter() throws {
    var state = drawn(RoomDraft(corners: ScanFixture.rectangle, height: 2500))
    let door = OpeningDraft(kind: .door, offset: 1500, width: 1000, height: 2000, sill: 0)
    try state.edit { draft throws(RoomEditError) in try draft.put(door, on: 0) }
    let loaded = try reloaded(state, rows: state.measurements + [
      row(state, .openingOffset(door.id), 3100, .tape), row(state, .openingWidth(door.id), 850, .tape, at: 1),
    ])
    #expect(loaded.conflicts.isEmpty)
    #expect(loaded.draft.opening(door.id)?.opening.offset == 3100)
    #expect(loaded.draft.opening(door.id)?.opening.width == 850)
    try expectHonest(loaded, "loaded")
  }

  @Test func aValueThatFitsAfterAnEditAppliesAtOnce() throws {
    var state = drawn(RoomDraft(corners: ScanFixture.rectangle, height: 2500))
    let door = OpeningDraft(kind: .door, offset: 500, width: 900, height: 2000, sill: 0)
    try state.edit { draft throws(RoomEditError) in try draft.put(door, on: 0) }
    state = try reloaded(state, rows: state.measurements + [row(state, .openingOffset(door.id), 3500, .tape)])
    #expect(state.conflicts.keys.contains(.openingOffset(door.id)))
    try state.edit { $0 = $0.moving(wall: 1, by: -600)! }
    #expect(state.conflicts.isEmpty)
    #expect(state.draft.opening(door.id)?.opening.offset == 3500)
    try expectHonest(state, "moved")
  }

  @Test func otherEstimatesAreKeptButDoNotMoveThePlan() throws {
    let state = drawn(RoomDraft(corners: ScanFixture.rectangle, height: 2500))
    let wall = MeasurementPlacement.wallLength(state.draft.walls[1].id)
    let photo = row(state, wall, 3050, .lidarPhoto)
    let tape = row(state, .wallLength(state.draft.walls[0].id), 3900, .tape)
    let loaded = try reloaded(state, rows: state.measurements + [photo, tape])
    #expect(loaded.measurements.first { $0.id == photo.id }?.length == photo.length)
    #expect(loaded.displayed(wall)?.length == .meters(3))
    #expect(!loaded.isConfirmed(wall))
  }

  @Test func wallsTheScanDidNotSeeAreNotCalledAScan() throws {
    var draft = RoomDraft(corners: ScanFixture.rectangle, height: 2500)
    draft.walls[2].isGuessed = true
    let state = drawn(draft)
    #expect(state.draft.walls.map { state.current(.wallLength($0.id))?.source } == [.scan, .scan, .other, .scan])
  }

  #if canImport(Darwin)
    @Test func labelsMadeInAnotherLanguageStayAutomatic() throws {
      var state = drawn(RoomDraft(corners: ScanFixture.rectangle, height: 2500))
      let placement = MeasurementPlacement.wallLength(state.draft.walls[1].id)
      let labels = ["en", "de"].map { language in
        LabelLanguage.$current.withValue(language) { PlanLabels.text(for: placement, in: state.draft) }
      }
      #expect(labels == ["Wall B", "Wand B"])
      for label in labels { #expect(PlanLabels.isAutomatic(label, for: placement, in: state.draft)) }
      #expect(!PlanLabels.isAutomatic("Window wall", for: placement, in: state.draft))

      let first = MeasurementPlacement.wallLength(state.draft.walls[0].id)
      var rows = state.measurements
      for i in rows.indices where rows[i].placement == placement { rows[i].label = "Wand B" }
      for i in rows.indices where rows[i].placement == first { rows[i].label = "Window wall" }
      state = try reloaded(state, rows: rows)
      try state.edit { draft throws(RoomEditError) in try draft.split(wall: 0, at: 2000) }
      #expect(state.current(placement)?.label == PlanLabels.text(for: placement, in: state.draft))
      #expect(state.current(first)?.label == "Window wall")
    }
  #endif

  @Test func wallLetters() {
    #expect([0, 25, 26, 51, 52].map(PlanLabels.letter) == ["A", "Z", "AA", "AZ", "BA"])
  }
}
