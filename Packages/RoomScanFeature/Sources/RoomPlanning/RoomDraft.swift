import Foundation
import ScribelineStore

public struct RoomDraft: Hashable, Sendable {
  public var corners: [Vec2]
  public var walls: [WallDraft]

  public init(corners: [Vec2], walls: [WallDraft]) {
    self.corners = corners
    self.walls = walls
  }

  public init(corners: [Vec2], height: Double) {
    let ordered = Polygon.signedArea(corners) < 0 ? corners.reversed() : corners
    self.init(corners: ordered, walls: ordered.map { _ in WallDraft(height: height) })
  }
}

public struct WallDraft: Identifiable, Hashable, Sendable {
  public var id: UUID
  public var confirmedLength: Double?
  public var startHeight: Double
  public var endHeight: Double
  public var heightBreaks: [Vec2]
  public var openings: [OpeningDraft]
  public var isGuessed: Bool

  public init(
    id: UUID = UUID(),
    confirmedLength: Double? = nil,
    startHeight: Double,
    endHeight: Double,
    heightBreaks: [Vec2] = [],
    openings: [OpeningDraft] = [],
    isGuessed: Bool = false
  ) {
    self.id = id
    self.confirmedLength = confirmedLength
    self.startHeight = startHeight
    self.endHeight = endHeight
    self.heightBreaks = heightBreaks
    self.openings = openings
    self.isGuessed = isGuessed
  }

  public init(id: UUID = UUID(), confirmedLength: Double? = nil, height: Double, isGuessed: Bool = false) {
    self.init(
      id: id, confirmedLength: confirmedLength, startHeight: height, endHeight: height, isGuessed: isGuessed
    )
  }

  public var isLevel: Bool { heightBreaks.isEmpty && abs(startHeight - endHeight) < 0.05 }
  public var lowestHeight: Double { heightBreaks.map(\.y).reduce(min(startHeight, endHeight), min) }
  public var greatestHeight: Double { heightBreaks.map(\.y).reduce(max(startHeight, endHeight), max) }
}

public struct OpeningDraft: Identifiable, Hashable, Sendable {
  public enum Dimension: CaseIterable, Sendable {
    case offset, width, height, sill
  }

  public var id: UUID
  public var kind: OpeningKind
  public var offset: Double
  public var width: Double
  public var height: Double
  public var sill: Double
  public var confirmed: Set<Dimension>

  public init(
    id: UUID = UUID(),
    kind: OpeningKind,
    offset: Double,
    width: Double,
    height: Double,
    sill: Double,
    confirmed: Set<Dimension> = []
  ) {
    self.id = id
    self.kind = kind
    self.offset = offset
    self.width = width
    self.height = height
    self.sill = sill
    self.confirmed = confirmed
  }

  public var end: Double { offset + width }

  public subscript(dimension: Dimension) -> Double {
    get {
      switch dimension {
      case .offset: offset
      case .width: width
      case .height: height
      case .sill: sill
      }
    }
    set {
      switch dimension {
      case .offset: offset = newValue
      case .width: width = newValue
      case .height: height = newValue
      case .sill: sill = newValue
      }
    }
  }
}

extension [OpeningDraft] {
  var overlap: Bool {
    let sorted = sorted { $0.offset < $1.offset }
    return zip(sorted, sorted.dropFirst()).contains { $1.offset < $0.end - RoomDraft.tolerance }
  }
}

extension RoomDraft {
  public func start(of wall: Int) -> Vec2 { corners[wall] }
  public func end(of wall: Int) -> Vec2 { corners[(wall + 1) % corners.count] }
  public func length(of wall: Int) -> Double { start(of: wall).distance(to: end(of: wall)) }
  public func direction(of wall: Int) -> Vec2 { (end(of: wall) - start(of: wall)).normalized }
  public func index(of wall: UUID) -> Int? { walls.firstIndex { $0.id == wall } }

  public func opening(_ id: UUID) -> (wall: Int, opening: OpeningDraft)? {
    for i in walls.indices {
      if let opening = walls[i].openings.first(where: { $0.id == id }) { return (i, opening) }
    }
    return nil
  }

  public func point(on wall: Int, at offset: Double) -> Vec2 {
    start(of: wall) + direction(of: wall) * offset
  }

  public func innerAngle(at corner: Int) -> Double {
    let previous = (corner + corners.count - 1) % corners.count
    return .pi - angleDifference(direction(of: corner).angle, direction(of: previous).angle)
  }

  public var area: Double { abs(Polygon.signedArea(corners)) }
  public var perimeter: Double { walls.indices.reduce(0) { $0 + length(of: $1) } }
  public var isConfirmed: Bool { walls.allSatisfy { $0.confirmedLength != nil } }

  public var bounds: (min: Vec2, max: Vec2) {
    guard let first = corners.first else { return (.zero, .zero) }
    return corners.reduce((first, first)) {
      (Vec2(min($0.0.x, $1.x), min($0.0.y, $1.y)), Vec2(max($0.1.x, $1.x), max($0.1.y, $1.y)))
    }
  }

  public func topProfile(of wall: Int) -> [Vec2] {
    let draft = walls[wall]
    return [Vec2(0, draft.startHeight)] + draft.heightBreaks + [Vec2(length(of: wall), draft.endHeight)]
  }

  public func height(of wall: Int, at offset: Double) -> Double {
    let top = topProfile(of: wall)
    guard let next = top.firstIndex(where: { $0.x >= offset }) else { return walls[wall].endHeight }
    guard next > 0 else { return walls[wall].startHeight }
    let (a, b) = (top[next - 1], top[next])
    return b.x - a.x < 1e-9 ? b.y : a.y + (b.y - a.y) * (offset - a.x) / (b.x - a.x)
  }
}
