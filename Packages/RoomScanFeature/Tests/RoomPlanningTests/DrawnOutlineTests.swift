import Foundation
import Testing
@testable import RoomPlanning

@Suite struct DrawnOutlineTests {
  @Test func drawingARoomByHand() throws {
    var outline = DrawnOutline()
    for point in [Vec2(12, -8), Vec2(4020, 90), Vec2(3960, 3010), Vec2(30, 2960)] {
      let closed = outline.add(outline.snapped(point, tolerance: 150))
      #expect(!closed)
    }
    #expect(outline.corners == ScanFixture.rectangle)
    let closed = outline.add(outline.snapped(Vec2(60, 70), tolerance: 150))
    #expect(closed)
    let room = try #require(outline.room(height: 2500))
    #expect(room.walls.count == 4)
    #expect(room.area == 12_000_000)
  }

  @Test func typedLengthsSurviveEitherDrawingDirection() throws {
    for reversed in [false, true] {
      var outline = DrawnOutline()
      outline.add(.zero)
      outline.add(reversed ? Vec2(0, 1000) : Vec2(1000, 0))
      outline.setLastLength(2500)
      outline.add(Vec2(3000, 3000))
      let room = try #require(outline.room(height: 2500))
      #expect(Polygon.signedArea(room.corners) > 0)
      #expect(room.walls.compactMap(\.confirmedLength) == [2500])
      for i in room.walls.indices {
        if let confirmed = room.walls[i].confirmedLength { #expect(abs(room.length(of: i) - confirmed) < 1e-9) }
      }
    }
  }

  @Test func crossingLinesAreRefused() {
    var outline = DrawnOutline()
    for point in [Vec2(0, 0), Vec2(2000, 0), Vec2(2000, 2000)] { outline.add(point) }
    outline.add(Vec2(1000, -1000))
    #expect(outline.corners.count == 3)
    outline.removeLast()
    #expect(outline.corners.count == 2)
    #expect(outline.confirmed.count == 1)
    #expect(!outline.canClose)
  }

  @Test func clearingATypedLengthMakesItAnEstimateAgain() {
    var outline = DrawnOutline()
    outline.add(Vec2(0, 0))
    outline.add(Vec2(3000, 0))
    outline.setLastLength(3456)
    #expect(outline.lastLength == 3456)
    #expect(outline.corners[1] == Vec2(3456, 0))
    outline.setLastLength(nil)
    #expect(outline.lastLength == nil)
    #expect(outline.corners[1] == Vec2(3000, 0))
  }

  @Test func aTypedLengthCannotEndNextToTheStart() throws {
    var outline = DrawnOutline()
    for point in [Vec2(0, 0), Vec2(1000, 0), Vec2(1000, 1000), Vec2(500, 500)] { outline.add(point) }
    let reachesStart = outline.setLastLength(1414.2)
    #expect(!reachesStart)
    #expect(outline.canClose)
    let shape = try #require(outline.room(height: 2400)).shape
    #expect(RoomDraft(shape: shape) != nil)
  }

  @Test func aTypedLengthCannotCrossAnotherWall() {
    var outline = DrawnOutline()
    for point in [Vec2(0, 0), Vec2(3000, 0), Vec2(3000, 3000), Vec2(1000, 3000), Vec2(1000, 1000)] { outline.add(point) }
    let before = outline
    outline.setLastLength(400)
    let tooLong = outline.setLastLength(4000)
    #expect(!tooLong)
    #expect(outline == before)
    let fits = outline.setLastLength(2500)
    #expect(fits)
    #expect(outline.canClose)
  }
}
