import Foundation
import Testing

@testable import ScribelineCore

@Suite struct RoomShapeTests {
  @Test func rectangle() {
    let shape = RoomShape.rectangle(width: .meters(4), depth: .meters(3), height: .meters(2.4))
    #expect(shape.floorAreaInSquareMeters == 12)
    #expect(shape.perimeter == .meters(14))
    #expect(shape.segments.map(\.length) == [.meters(4), .meters(3), .meters(4), .meters(3)])
    #expect(shape.segments.last?.end == .zero)
  }

  @Test func lShape() {
    let corners = [(0, 0), (4, 0), (4, 2), (2, 2), (2, 3), (0, 3)]
    let shape = RoomShape(
      walls: corners.map {
        Wall(start: RoomPoint(x: .meters(Double($0.0)), y: .meters(Double($0.1))), height: .meters(2.4))
      }
    )
    #expect(abs(shape.floorAreaInSquareMeters - 10) < 1e-9)
  }

  @Test func emptyShape() {
    let shape = RoomShape(walls: [])
    #expect(shape.segments.isEmpty)
    #expect(shape.floorAreaInSquareMeters == 0)
  }

  @Test func survivesEncoding() throws {
    var shape = RoomShape.rectangle(width: .meters(4), depth: .meters(3), height: .meters(2.4))
    shape.openings = [
      Opening(wallID: shape.walls[0].id, kind: .door, offset: .meters(1), width: .millimeters(900), height: .meters(2))
    ]
    let decoded = try JSONDecoder().decode(RoomShape.self, from: JSONEncoder().encode(shape))
    #expect(decoded == shape)
  }
}
