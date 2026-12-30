import Foundation
import StructuredQueries

public struct RoomPoint: Hashable, Codable, Sendable {
  public var x: Length
  public var y: Length

  public init(x: Length, y: Length) {
    self.x = x
    self.y = y
  }

  public static let zero = RoomPoint(x: .zero, y: .zero)

  public func distance(to other: RoomPoint) -> Length {
    let dx = Double(other.x.rawValue - x.rawValue)
    let dy = Double(other.y.rawValue - y.rawValue)
    return Length(rawValue: Int((dx * dx + dy * dy).squareRoot().rounded()))
  }
}

public struct WallHeight: Hashable, Codable, Sendable {
  public var offset: Length
  public var height: Length

  public init(offset: Length, height: Length) {
    self.offset = offset
    self.height = height
  }
}

public struct Wall: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var start: RoomPoint
  public var startHeight: Length
  public var endHeight: Length
  public var heightBreaks: [WallHeight]

  public init(
    id: UUID = UUID(),
    start: RoomPoint,
    startHeight: Length,
    endHeight: Length,
    heightBreaks: [WallHeight] = []
  ) {
    self.id = id
    self.start = start
    self.startHeight = startHeight
    self.endHeight = endHeight
    self.heightBreaks = heightBreaks
  }

  public init(id: UUID = UUID(), start: RoomPoint, height: Length) {
    self.init(id: id, start: start, startHeight: height, endHeight: height)
  }
}

public struct Opening: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var wallID: Wall.ID
  public var kind: OpeningKind
  public var offset: Length
  public var width: Length
  public var height: Length
  public var sillHeight: Length

  public init(
    id: UUID = UUID(),
    wallID: Wall.ID,
    kind: OpeningKind,
    offset: Length,
    width: Length,
    height: Length,
    sillHeight: Length = .zero
  ) {
    self.id = id
    self.wallID = wallID
    self.kind = kind
    self.offset = offset
    self.width = width
    self.height = height
    self.sillHeight = sillHeight
  }
}

public enum OpeningKind: String, StoredEnum {
  case door, window, passage

  public static let fallback = Self.passage
}

public struct WallSegment: Identifiable, Hashable, Sendable {
  public var wall: Wall
  public var end: RoomPoint

  public var id: Wall.ID { wall.id }
  public var start: RoomPoint { wall.start }
  public var length: Length { start.distance(to: end) }
}

public struct RoomShape: Hashable, Codable, Sendable {
  public var walls: [Wall]
  public var openings: [Opening]

  public init(walls: [Wall], openings: [Opening] = []) {
    self.walls = walls
    self.openings = openings
  }

  public static func rectangle(width: Length, depth: Length, height: Length) -> RoomShape {
    RoomShape(
      walls: [
        RoomPoint.zero,
        RoomPoint(x: width, y: .zero),
        RoomPoint(x: width, y: depth),
        RoomPoint(x: .zero, y: depth),
      ].map { Wall(start: $0, height: height) }
    )
  }

  public var corners: [RoomPoint] { walls.map(\.start) }

  public var segments: [WallSegment] {
    walls.indices.map { index in
      WallSegment(wall: walls[index], end: walls[(index + 1) % walls.count].start)
    }
  }

  public func segment(_ id: Wall.ID) -> WallSegment? {
    segments.first { $0.id == id }
  }

  public var perimeter: Length {
    segments.reduce(.zero) { $0 + $1.length }
  }

  public var floorAreaInSquareMeters: Double {
    let doubled = segments.reduce(0.0) { sum, segment in
      sum + segment.start.x.meters * segment.end.y.meters - segment.end.x.meters * segment.start.y.meters
    }
    return abs(doubled) / 2
  }
}
