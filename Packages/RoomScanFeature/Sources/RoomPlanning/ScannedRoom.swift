import Foundation

public struct ScannedSurface: Hashable, Sendable {
  public enum Kind: Sendable {
    case wall, floor, door, window, opening
  }

  public var id: UUID
  public var kind: Kind
  public var parent: UUID?
  public var transform: [SIMD4<Float>]
  public var dimensions: SIMD3<Float>
  public var polygon: [SIMD3<Float>]
  public var isCurved: Bool
  public var isUncertain: Bool

  public init(
    id: UUID = UUID(),
    kind: Kind,
    parent: UUID? = nil,
    transform: [SIMD4<Float>],
    dimensions: SIMD3<Float>,
    polygon: [SIMD3<Float>] = [],
    isCurved: Bool = false,
    isUncertain: Bool = false
  ) {
    self.id = id
    self.kind = kind
    self.parent = parent
    self.transform = transform
    self.dimensions = dimensions
    self.polygon = polygon
    self.isCurved = isCurved
    self.isUncertain = isUncertain
  }

  func world(_ p: SIMD3<Float>) -> SIMD3<Double> {
    let v = transform[0] * p.x + transform[1] * p.y + transform[2] * p.z + transform[3]
    return SIMD3(Double(v.x), Double(v.y), Double(v.z)) * 1000
  }

  func plan(_ p: SIMD3<Float>) -> Vec2 {
    let w = world(p)
    return Vec2(w.x, w.z)
  }

  var start: Vec2 { plan([-dimensions.x / 2, 0, 0]) }
  var end: Vec2 { plan([dimensions.x / 2, 0, 0]) }
  var bottom: Double { world([0, -dimensions.y / 2, 0]).y }
  var top: Double { world([0, dimensions.y / 2, 0]).y }
}

public struct ScannedRoom: Hashable, Sendable {
  public var surfaces: [ScannedSurface]

  public init(surfaces: [ScannedSurface]) {
    self.surfaces = surfaces
  }

  public func count(of kind: ScannedSurface.Kind) -> Int { all(kind).count }
  public var wallLines: [[Vec2]] { all(.wall).map { [$0.start, $0.end] } }

  func all(_ kinds: ScannedSurface.Kind...) -> [ScannedSurface] {
    surfaces.filter { kinds.contains($0.kind) }
  }
}

public enum ScanNote: Hashable, Sendable {
  case curvedWall(UUID)
  case guessedWall(UUID)
  case uncertainWall(UUID)
  case wallsLeftOut(Int)
  case openingsLeftOut(Int)
}

public struct ScanAlignment: Hashable, Sendable {
  public var rotation: Double
  public var offset: Vec2
  public var floorLevel: Double

  public func toPlan(_ scan: Vec2) -> Vec2 { scan.rotated(by: rotation) + offset }
  public func toScan(_ plan: Vec2) -> Vec2 { (plan - offset).rotated(by: -rotation) }
}

public struct ImportedScan: Hashable, Sendable {
  public var shape: RoomDraft
  public var notes: [ScanNote]
  public var alignment: ScanAlignment
}

public enum ScanImportError: Error, Equatable, Sendable {
  case noClosedOutline
}
