import Foundation
import ScribelineStore

extension Length {
  public init(roundingMillimeters value: Double) {
    self = Length(checking: value, in: .millimeters) ?? .zero
  }
}

extension RoomDraft {
  public init?(shape: RoomShape) {
    guard shape.walls.count > 2 else { return nil }
    let openings = Dictionary(grouping: shape.openings, by: \.wallID)
    self.init(
      corners: shape.walls.map { Vec2($0.start.x.millimeters, $0.start.y.millimeters) },
      walls: shape.walls.map { wall in
        WallDraft(
          id: wall.id,
          startHeight: wall.startHeight.millimeters,
          endHeight: wall.endHeight.millimeters,
          heightBreaks: wall.heightBreaks.map { Vec2($0.offset.millimeters, $0.height.millimeters) },
          openings: (openings[wall.id] ?? []).map(OpeningDraft.init).sorted { $0.offset < $1.offset }
        )
      }
    )
  }

  public var shape: RoomShape {
    RoomShape(
      walls: walls.indices.map { i in
        let wall = walls[i]
        return Wall(
          id: wall.id,
          start: RoomPoint(x: Length(roundingMillimeters: corners[i].x), y: Length(roundingMillimeters: corners[i].y)),
          startHeight: Length(roundingMillimeters: wall.startHeight),
          endHeight: Length(roundingMillimeters: wall.endHeight),
          heightBreaks: wall.heightBreaks.map {
            WallHeight(offset: Length(roundingMillimeters: $0.x), height: Length(roundingMillimeters: $0.y))
          }
        )
      },
      openings: walls.flatMap { wall in
        wall.openings.map { opening in
          Opening(
            id: opening.id,
            wallID: wall.id,
            kind: opening.kind,
            offset: Length(roundingMillimeters: opening.offset),
            width: Length(roundingMillimeters: opening.width),
            height: Length(roundingMillimeters: opening.height),
            sillHeight: Length(roundingMillimeters: opening.sill)
          )
        }
      }
    )
  }
}

extension OpeningDraft {
  init(_ opening: Opening) {
    self.init(
      id: opening.id,
      kind: opening.kind,
      offset: opening.offset.millimeters,
      width: opening.width.millimeters,
      height: opening.height.millimeters,
      sill: opening.sillHeight.millimeters
    )
  }
}
