import Foundation
import ScribelineStore
import Testing

@testable import RoomPlanning

@Suite struct RoomSketchTests {
  private func rectangle() -> RoomSketch {
    var sketch = RoomSketch()
    sketch.lengths = [.width: .meters(4.2), .depth: .meters(3)]
    return sketch
  }

  @Test func typedLengthsAreConfirmed() throws {
    var sketch = rectangle()
    sketch.lengths[.height] = .meters(2.51)
    let state = try #require(sketch.state(projectID: UUID(), roomID: UUID()))
    #expect(state.isConfirmed(.wallLength(state.draft.walls[0].id)))
    #expect(state.isConfirmed(.wallLength(state.draft.walls[1].id)))
    #expect(!state.isConfirmed(.wallLength(state.draft.walls[2].id)))
    #expect(state.isConfirmed(.ceilingHeight))
    #expect(state.draft.walls.allSatisfy { $0.startHeight == 2510 })
  }

  @Test func theUsualHeightStaysAnEstimate() throws {
    let state = try #require(rectangle().state(projectID: UUID(), roomID: UUID()))
    #expect(!state.isConfirmed(.ceilingHeight))
    #expect(state.displayed(.ceilingHeight)?.length == .millimeters(RoomSketch.usualHeight))
  }

  @Test func roughLengthsStayEstimates() throws {
    var sketch = rectangle()
    sketch.lengths[.height] = .meters(2.51)
    sketch.isRough = true
    let state = try #require(sketch.state(projectID: UUID(), roomID: UUID()))
    #expect(state.placements.allSatisfy { !state.isConfirmed($0) })
    #expect(state.displayed(.ceilingHeight)?.length == .meters(2.51))
  }

  @Test func incompleteOrImpossibleShapesGiveNoRoom() {
    var sketch = rectangle()
    sketch.form = .lShape
    #expect(sketch.draft == nil)
    sketch.lengths[.cutWidth] = .meters(5)
    sketch.lengths[.cutDepth] = .meters(1)
    #expect(sketch.draft == nil)
    sketch.lengths[.cutWidth] = .meters(1)
    #expect(sketch.draft?.corners.count == 6)
    sketch.form = .free
    #expect(sketch.draft == nil)
    for point in [Vec2(0, 0), Vec2(4000, 0), Vec2(4000, 3000)] { sketch.outline.add(point) }
    #expect(sketch.draft == nil)
    sketch.isClosed = true
    #expect(sketch.draft?.corners.count == 3)
  }
}
