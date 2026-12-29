import Foundation

public struct RoomMesh: Hashable, Sendable {
  public enum Surface: Hashable, Sendable {
    case floor, wall, cap, door, window
  }

  public struct Part: Hashable, Sendable {
    public var surface: Surface
    public var wall: UUID?
    public var positions: [SIMD3<Float>] = []
    public var normals: [SIMD3<Float>] = []
    public var indices: [UInt32] = []

    mutating func add(_ points: [SIMD3<Double>], triangles: [Int]) {
      guard triangles.count > 2 else { return }
      let (a, b, c) = (points[triangles[0]], points[triangles[1]], points[triangles[2]])
      let (u, v) = (b - a, c - a)
      let normal = SIMD3(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
      let length = (normal * normal).sum().squareRoot()
      guard length > 0 else { return }
      let base = UInt32(positions.count)
      positions += points.map { SIMD3<Float>($0) }
      normals += points.map { _ in SIMD3<Float>(normal / length) }
      indices += triangles.map { base + UInt32($0) }
    }

    mutating func addQuad(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ c: SIMD3<Double>, _ d: SIMD3<Double>) {
      add([a, b, c, d], triangles: [0, 1, 2, 0, 2, 3])
    }
  }

  public var parts: [Part]
  public var size: SIMD3<Float>

  public init(_ shape: RoomDraft, wallThickness: Double = 100) {
    let bounds = shape.bounds
    let center = (bounds.min + bounds.max) / 2
    func world(_ p: Vec2, _ height: Double) -> SIMD3<Double> {
      SIMD3(p.x - center.x, height, p.y - center.y) / 1000
    }

    var floor = Part(surface: .floor)
    floor.add(shape.corners.map { world($0, 0) }, triangles: Polygon.triangulate(shape.corners).reversed())
    parts = [floor]

    let outer = Self.outerCorners(shape, wallThickness)
    for i in shape.walls.indices {
      let id = shape.walls[i].id
      let length = shape.length(of: i)
      var face = Part(surface: .wall, wall: id)
      var cap = Part(surface: .cap, wall: id)
      var door = Part(surface: .door, wall: id)
      var window = Part(surface: .window, wall: id)
      func quad(_ part: inout Part, _ x0: Double, _ x1: Double, _ low: Double, _ top0: Double, _ top1: Double) {
        guard x1 - x0 > 0.1, max(top0, top1) - low > 0.1 else { return }
        let (a, b) = (shape.point(on: i, at: x0), shape.point(on: i, at: x1))
        part.addQuad(world(a, low), world(b, low), world(b, max(low, top1)), world(a, max(low, top0)))
      }

      let top = shape.topProfile(of: i)
      let stops = ([0, length] + top.map(\.x) + shape.walls[i].openings.flatMap { [$0.offset, $0.end] })
        .map { min(max($0, 0), length) }.sorted()
      for (x0, x1) in zip(stops, stops.dropFirst()) where x1 - x0 > 0.1 {
        let (h0, h1) = (shape.height(of: i, at: x0), shape.height(of: i, at: x1))
        let middle = (x0 + x1) / 2
        guard let hole = shape.walls[i].openings.first(where: { $0.offset < middle && middle < $0.end }) else {
          quad(&face, x0, x1, 0, h0, h1)
          continue
        }
        let head = hole.sill + hole.height
        quad(&face, x0, x1, 0, min(hole.sill, h0), min(hole.sill, h1))
        quad(&face, x0, x1, head, h0, h1)
        switch hole.kind {
        case .door: quad(&door, x0, x1, hole.sill, min(head, h0), min(head, h1))
        case .window: quad(&window, x0, x1, hole.sill, min(head, h0), min(head, h1))
        case .passage: break
        }
      }

      let (outerStart, outerEnd) = (outer[i], outer[(i + 1) % outer.count])
      for (p, q) in zip(top, top.dropFirst()) where q.x - p.x > 0.1 {
        let (a, b) = (shape.point(on: i, at: p.x), shape.point(on: i, at: q.x))
        let c = outerStart + (outerEnd - outerStart) * (q.x / length)
        let d = outerStart + (outerEnd - outerStart) * (p.x / length)
        cap.addQuad(world(a, p.y), world(b, q.y), world(c, q.y), world(d, p.y))
      }
      parts += [face, cap, door, window].filter { !$0.indices.isEmpty }
    }

    let height = shape.walls.indices.flatMap { shape.topProfile(of: $0).map(\.y) }.max() ?? 0
    size = SIMD3<Float>(SIMD3(bounds.max.x - bounds.min.x, height, bounds.max.y - bounds.min.y) / 1000)
  }

  static func outerCorners(_ shape: RoomDraft, _ thickness: Double) -> [Vec2] {
    shape.corners.indices.map { i in
      let before = shape.direction(of: shape.previous(i))
      let after = shape.direction(of: i)
      let bisector = (before.perpendicular + after.perpendicular).normalized
      let stretch = max(bisector.dot(after.perpendicular), 0.35)
      return shape.corners[i] + bisector * (-thickness / stretch)
    }
  }
}
