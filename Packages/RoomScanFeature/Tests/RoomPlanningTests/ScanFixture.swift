import Foundation
@testable import RoomPlanning

enum ScanFixture {
  static func surface(
    _ kind: ScannedSurface.Kind, from a: Vec2, to b: Vec2, bottom: Double = 0, height: Double,
    id: UUID = UUID(), parent: UUID? = nil, polygon: [SIMD3<Float>] = []
  ) -> ScannedSurface {
    let u = (b - a).normalized
    let middle = (a + b) / 2 / 1000
    return ScannedSurface(
      id: id, kind: kind, parent: parent,
      transform: [
        [Float(u.x), 0, Float(u.y), 0],
        [0, 1, 0, 0],
        [Float(-u.y), 0, Float(u.x), 0],
        [Float(middle.x), Float((bottom + height / 2) / 1000), Float(middle.y), 1],
      ],
      dimensions: [Float(a.distance(to: b) / 1000), Float(height / 1000), 0],
      polygon: polygon
    )
  }

  static func floor(_ corners: [Vec2], level: Double = 0) -> ScannedSurface {
    let center = corners.reduce(.zero, +) / Double(corners.count)
    return ScannedSurface(
      kind: .floor,
      transform: [
        [1, 0, 0, 0], [0, 0, 1, 0], [0, -1, 0, 0],
        [Float(center.x / 1000), Float(level / 1000), Float(center.y / 1000), 1],
      ],
      dimensions: [10, 10, 0],
      polygon: corners.map { [Float(($0.x - center.x) / 1000), Float(($0.y - center.y) / 1000), 0] }
    )
  }

  static func walls(_ corners: [Vec2], height: Double = 2500, bottom: Double = 0) -> [ScannedSurface] {
    corners.indices.map {
      surface(.wall, from: corners[$0], to: corners[($0 + 1) % corners.count], bottom: bottom, height: height)
    }
  }

  static let rectangle = [Vec2(0, 0), Vec2(4000, 0), Vec2(4000, 3000), Vec2(0, 3000)]
  static let lShape = [
    Vec2(0, 0), Vec2(5000, 0), Vec2(5000, 2000), Vec2(3000, 2000), Vec2(3000, 4000), Vec2(0, 4000),
  ]
}

struct SeededGenerator: RandomNumberGenerator {
  var state: UInt64

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}
