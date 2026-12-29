import Foundation
import Testing
@testable import RoomPlanning

@Suite struct RoomEditingTests {
  var room = RoomDraft(corners: ScanFixture.rectangle, height: 2500)

  @Test func confirmingALengthCorrectsTheRoom() throws {
    var room = room
    try room.setLength(3920, of: 0)
    #expect(abs(room.length(of: 0) - 3920) < 1e-6)
    #expect(abs(room.length(of: 2) - 3920) < 1e-6)
    #expect(room.walls[0].confirmedLength == 3920)
    #expect(room.walls[2].confirmedLength == nil)
    #expect(!room.isConfirmed)
  }

  @Test func failedConfirmationLeavesTheRoomAlone() throws {
    var room = room
    try room.setLength(3000, of: 1)
    try room.setLength(4000, of: 2)
    try room.setLength(3000, of: 3)
    let before = room
    #expect(throws: RoomEditError.conflict(.doesNotClose(gap: 2000))) { try room.setLength(12000, of: 0) }
    #expect(room == before)
    #expect(throws: RoomEditError.tooSmall) { try room.setLength(0, of: 0) }
  }

  @Test func openingsFollowTheirWall() throws {
    var room = room
    try room.put(OpeningDraft(kind: .window, offset: 1500, width: 1000, height: 1200, sill: 900), on: 0)
    try room.setLength(4400, of: 0)
    #expect(abs(room.walls[0].openings[0].offset - 1700) < 1e-6)
    #expect(room.walls[0].openings[0].width == 1000)
  }

  @Test func openingsDoNotSlideOntoEachOther() throws {
    var room = room
    let door = OpeningDraft(kind: .door, offset: 100, width: 1800, height: 2000, sill: 0)
    let window = OpeningDraft(kind: .window, offset: 2000, width: 1800, height: 1200, sill: 900)
    try room.put(door, on: 0)
    try room.put(window, on: 0)
    try room.setLength(3000, of: 0)
    #expect(!room.walls[0].openings.overlap)
    #expect(room.walls[0].openings.allSatisfy { $0.width == 1350 })
  }

  @Test func confirmedOpeningBlocksAWallThatIsTooShort() throws {
    var room = room
    let door = OpeningDraft(kind: .door, offset: 3000, width: 900, height: 2000, sill: 0, confirmed: [.offset, .width])
    try room.put(door, on: 0)
    #expect(throws: RoomEditError.openingDoesNotFit(door.id)) { try room.setLength(3500, of: 0) }
    #expect(room.length(of: 0) == 4000)
  }

  @Test func openingsMustFit() throws {
    var room = room
    try room.put(OpeningDraft(kind: .door, offset: 100, width: 900, height: 2000, sill: 0), on: 0)
    #expect(throws: RoomEditError.openingsOverlap) {
      try room.put(OpeningDraft(kind: .door, offset: 900, width: 900, height: 2000, sill: 0), on: 0)
    }
    let high = OpeningDraft(kind: .window, offset: 2000, width: 900, height: 2000, sill: 900)
    #expect(throws: RoomEditError.openingDoesNotFit(high.id)) { try room.put(high, on: 0) }
    let suggested = try #require(room.newOpening(.window, on: 0))
    try room.put(suggested, on: 0)
    #expect(room.walls[0].openings.count == 2)
    var moved = suggested
    moved.offset = 10
    moved.width = 500
    try room.put(moved, on: 1)
    #expect(room.walls[0].openings.count == 1)
    #expect(room.walls[1].openings.map(\.id) == [suggested.id])
    room.remove(opening: suggested.id)
    #expect(room.walls[1].openings.isEmpty)
  }

  @Test func movingAWallKeepsRightAngles() throws {
    let moved = try #require(room.moving(wall: 1, by: -300))
    #expect(abs(moved.length(of: 0) - 4300) < 1e-6)
    #expect(abs(moved.length(of: 1) - 3000) < 1e-6)
    #expect(room.moving(wall: 1, by: 5000) == nil)
  }

  @Test func confirmedWallsResistDragging() throws {
    var room = room
    try room.setLength(4000, of: 0)
    #expect(!room.canMove(wall: 1))
    #expect(room.canMove(wall: 0))
    let moved = try #require(room.moving(corner: 1, to: Vec2(5000, 200)))
    #expect(abs(moved.length(of: 0) - 4000) < 1e-6)
    try room.setLength(3000, of: 1)
    #expect(!room.canMove(corner: 1))
    #expect(room.moving(corner: 1, to: Vec2(5000, 200)) == nil)
  }

  @Test func splitAndRemoveCornerAreInverse() throws {
    var room = room
    try room.put(OpeningDraft(kind: .door, offset: 200, width: 900, height: 2000, sill: 0), on: 0)
    try room.put(OpeningDraft(kind: .window, offset: 2500, width: 900, height: 1000, sill: 900), on: 0)
    let original = room
    let corner = try room.split(wall: 0, at: 2000)
    #expect(room.corners.count == 5)
    #expect(room.walls[0].openings.count == 1)
    #expect(abs(room.walls[1].openings[0].offset - 500) < 1e-9)
    try room.remove(corner: corner)
    #expect(room == original)
  }

  @Test func splittingUnderASlopeKeepsTheCeiling() throws {
    var room = room
    room.walls[0].startHeight = 1000
    room.walls[0].heightBreaks = [Vec2(1500, 2500)]
    let original = room
    let corner = try room.split(wall: 0, at: 1000)
    #expect(room.walls[0].endHeight == 2000)
    #expect(room.walls[1].startHeight == 2000)
    #expect(room.walls[1].heightBreaks == [Vec2(500, 2500)])
    try room.remove(corner: corner)
    #expect(room == original)
  }

  @Test func removingTheFirstCornerKeepsWallsAndCornersInStep() throws {
    var room = RoomDraft(corners: ScanFixture.lShape, height: 2500)
    let ids = room.walls.map(\.id)
    try room.remove(corner: 0)
    #expect(room.corners.count == 5)
    #expect(room.walls.map(\.id) == Array(ids[1...5]))
    #expect(room.start(of: 4) == Vec2(0, 4000))
    #expect(room.end(of: 4) == Vec2(5000, 0))
    var triangle = RoomDraft(corners: Array(ScanFixture.rectangle.prefix(3)), height: 2500)
    #expect(throws: RoomEditError.tooFewCorners) { try triangle.remove(corner: 0) }
  }

  @Test func squareUp() throws {
    var room = RoomDraft(
      corners: [Vec2(0, 0), Vec2(4000, 60), Vec2(3950, 3040), Vec2(30, 2990)], height: 2500
    )
    try room.setLength(4000, of: 0)
    try room.squareUp()
    for i in 0..<4 { #expect(abs(room.innerAngle(at: i) - .pi / 2) < 1e-6) }
    #expect(abs(room.length(of: 0) - 4000) < 1e-6)
    #expect(abs(room.length(of: 2) - 4000) < 1e-6)
  }

  @Test func heights() throws {
    var room = room
    let window = OpeningDraft(kind: .window, offset: 100, width: 900, height: 1200, sill: 900, confirmed: [.sill])
    try room.put(window, on: 0)
    try room.setHeight(2400, of: 0)
    #expect(room.walls[0].startHeight == 2400 && room.walls[0].isLevel)
    let before = room
    #expect(throws: RoomEditError.openingDoesNotFit(window.id)) { try room.setHeight(900, of: 0) }
    #expect(room == before)
  }

  @Test func innerAnglesOfAnLShape() {
    let angles = (0..<6).map { RoomDraft(corners: ScanFixture.lShape, height: 1).innerAngle(at: $0) * 180 / .pi }
    #expect(angles.map { $0.rounded() } == [90, 90, 90, 270, 90, 90])
  }

  @Test func templates() throws {
    let rectangle = RoomDraft.rectangle(width: 4000, depth: 3000, height: 2500)
    #expect(rectangle.area == 12_000_000)
    let l = try #require(RoomDraft.lShape(width: 5000, depth: 4000, cutWidth: 2000, cutDepth: 1500, height: 2500))
    #expect(l.area == 17_000_000)
    #expect(Polygon.signedArea(l.corners) > 0)
    for i in l.walls.indices {
      if let confirmed = l.walls[i].confirmedLength { #expect(abs(l.length(of: i) - confirmed) < 1e-9) }
    }
    #expect(RoomDraft.lShape(width: 1000, depth: 1000, cutWidth: 1000, cutDepth: 10, height: 1) == nil)
  }
}
