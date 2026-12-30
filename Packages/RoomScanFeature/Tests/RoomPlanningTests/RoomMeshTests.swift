import Foundation
import Testing
@testable import RoomPlanning

@Suite struct RoomMeshTests {
  func area(_ part: RoomMesh.Part) -> Double {
    stride(from: 0, to: part.indices.count, by: 3).reduce(0) { sum, i in
      let p = (0..<3).map { part.positions[Int(part.indices[i + $0])] }
      let (u, v) = (p[1] - p[0], p[2] - p[0])
      let c = SIMD3(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
      #expect((c * part.normals[Int(part.indices[i])]).sum() > 0)
      return sum + Double((c * c).sum().squareRoot()) / 2
    }
  }

  @Test func surfacesFaceTheRoom() {
    let shape = RoomDraft(corners: ScanFixture.lShape, height: 2500)
    let mesh = RoomMesh(shape)
    let floor = mesh.parts[0]
    #expect(floor.normals.allSatisfy { $0.y > 0.99 })
    #expect(abs(area(floor) - 16) < 1e-3)
    for i in shape.walls.indices {
      let face = mesh.parts.first { $0.surface == .wall && $0.wall == shape.walls[i].id }!
      let inward = shape.direction(of: i).perpendicular
      #expect(face.normals.allSatisfy { Double($0.x) * inward.x + Double($0.z) * inward.y > 0.99 })
      #expect(abs(area(face) - shape.length(of: i) * 2.5 / 1000) < 1e-3)
    }
    #expect(mesh.parts.filter { $0.surface == .cap }.allSatisfy { $0.normals.allSatisfy { $0.y > 0.99 } })
    #expect(mesh.size == [5, 2.5, 4])
  }

  @Test func openingsAreCutOut() throws {
    var shape = RoomDraft(corners: ScanFixture.rectangle, height: 2500)
    try shape.put(OpeningDraft(kind: .door, offset: 0, width: 1000, height: 2000, sill: 0), on: 0)
    try shape.put(OpeningDraft(kind: .window, offset: 2000, width: 1000, height: 1000, sill: 1000), on: 0)
    try shape.put(OpeningDraft(kind: .passage, offset: 1000, width: 1000, height: 2000, sill: 0), on: 1)
    let mesh = RoomMesh(shape)
    func total(_ surface: RoomMesh.Surface, _ wall: Int) -> Double {
      mesh.parts.filter { $0.surface == surface && $0.wall == shape.walls[wall].id }.map(area).reduce(0, +)
    }
    #expect(abs(total(.wall, 0) - (10 - 2 - 1)) < 1e-3)
    #expect(abs(total(.door, 0) - 2) < 1e-3)
    #expect(abs(total(.window, 0) - 1) < 1e-3)
    #expect(abs(total(.wall, 1) - (7.5 - 2)) < 1e-3)
  }

  @Test func slopedWallsAndCapsFaceUp() {
    var shape = RoomDraft(corners: ScanFixture.rectangle, height: 3000)
    shape.walls[0].startHeight = 1000
    shape.walls[0].heightBreaks = [Vec2(2000, 3000)]
    shape.walls[0].endHeight = 1000
    let mesh = RoomMesh(shape)
    let face = mesh.parts.first { $0.surface == .wall && $0.wall == shape.walls[0].id }!
    #expect(abs(area(face) - 8) < 1e-3)
    #expect(mesh.parts.filter { $0.surface == .cap }.allSatisfy { $0.normals.allSatisfy { $0.y > 0.5 } })
  }
}
