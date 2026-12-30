import Foundation
import ScribelineStore

public struct PlanArt: Hashable, Sendable {
  public enum Ink: Hashable, Sendable {
    case floor, wall, blank, text, secondary, estimate, active, activeText
  }

  public enum Item: Hashable, Sendable {
    case fill([Vec2], Ink)
    case line([Vec2], Ink, width: Double, isDashed: Bool)
    case dot(Vec2, radius: Double, Ink)
    case text(String, at: Vec2, angle: Double, size: Double, Ink, room: Double)
  }

  public static let wallThickness = 7.0

  public private(set) var items: [Item] = []
  private let draft: RoomDraft
  private let viewport: PlanViewport
  private let selection: PlanSelection?

  public init(_ draft: RoomDraft, viewport: PlanViewport, selection: PlanSelection? = nil, thickness: Double = wallThickness) {
    self.draft = draft
    self.viewport = viewport
    self.selection = selection
    addOutline(thickness)
  }

  private mutating func addOutline(_ thickness: Double) {
    let outer = draft.outerCorners(thickness: thickness / viewport.scale)
    func side(_ i: Int) -> [Vec2] {
      let next = draft.next(i)
      return screen([draft.corners[i], draft.corners[next], outer[next], outer[i]])
    }
    items.append(.fill(screen(outer), .wall))
    items.append(.fill(screen(draft.corners), .floor))
    for i in draft.walls.indices where draft.walls[i].isGuessed { items.append(.fill(side(i), .estimate)) }
    for i in draft.walls.indices where selection == .wall(draft.walls[i].id) { items.append(.fill(side(i), .active)) }
    for i in draft.walls.indices {
      for opening in draft.walls[i].openings {
        let outward = draft.direction(of: i).perpendicular * -(thickness / viewport.scale)
        let (a, b) = (draft.point(on: i, at: opening.offset), draft.point(on: i, at: opening.end))
        let hole = screen([a, b, b + outward, a + outward])
        let ink = selection == .opening(opening.id) ? Ink.active : .wall
        items.append(.fill(hole, .blank))
        switch opening.kind {
        case .window:
          items.append(.line([hole[0], hole[1]], ink, width: 1.5, isDashed: false))
          items.append(.line([hole[3], hole[2]], ink, width: 1.5, isDashed: false))
        case .door:
          items.append(.line([(hole[0] + hole[3]) / 2, (hole[1] + hole[2]) / 2], ink, width: 3, isDashed: false))
        case .passage:
          items.append(.line([(hole[0] + hole[3]) / 2, (hole[1] + hole[2]) / 2], ink, width: 1, isDashed: true))
        }
      }
    }
  }

  public mutating func addLetters(size: Double) {
    for i in draft.walls.indices where draft.length(of: i) * viewport.scale > size * 1.5 {
      let inward = draft.direction(of: i).perpendicular
      let middle = viewport.toScreen(draft.point(on: i, at: draft.length(of: i) / 2))
      let isActive = selection == .wall(draft.walls[i].id)
      items.append(.text(
        PlanLabels.letter(i), at: middle + inward * (size * 0.75 + 5), angle: 0, size: size,
        isActive ? .activeText : .secondary, room: .infinity
      ))
    }
  }

  public mutating func addDimensions(
    of state: RoomPlanState, textSize: Double, text: (MeasuredLength) -> String
  ) {
    for i in draft.walls.indices {
      let wall = draft.walls[i]
      guard let row = state.displayed(.wallLength(wall.id)) else { continue }
      let isConfirmed = row.status == .confirmed
      let isActive = selection == .wall(wall.id)
      let ink: Ink = isActive ? .active : isConfirmed ? .wall : .estimate
      let direction = draft.direction(of: i)
      let outward = direction.perpendicular * -1
      let shift = outward * (Self.wallThickness + 11)
      let ends = [draft.start(of: i), draft.end(of: i)].map { viewport.toScreen($0) + shift }
      items.append(.line(ends, ink, width: 1.5, isDashed: !isConfirmed))
      for end in ends {
        items.append(.line([end - outward * 4, end + outward * 4], ink, width: 1.5, isDashed: false))
      }
      items.append(.text(
        text(row),
        at: (ends[0] + ends[1]) / 2 + outward * (textSize * 0.6 + 5),
        angle: Self.readable(direction.angle),
        size: textSize,
        isActive ? .activeText : isConfirmed ? .text : .secondary,
        room: ends[0].distance(to: ends[1])
      ))
    }
  }

  public mutating func addHandles() {
    for i in draft.corners.indices {
      let ink: Ink = selection == .corner(draft.walls[i].id) ? .active : .wall
      let center = viewport.toScreen(draft.corners[i])
      items.append(.dot(center, radius: 8, ink))
      if draft.canMove(corner: i) { items.append(.dot(center, radius: 5, .blank)) }
    }
  }

  public static func margin(textSize: Double) -> Double { wallThickness + 11 + textSize * 1.2 + 10 }

  static func readable(_ angle: Double) -> Double {
    let turn = angleDifference(angle, 0)
    if turn > .pi / 2 - 1e-6 { return turn - .pi }
    return turn < -.pi / 2 - 1e-6 ? turn + .pi : turn
  }

  private func screen(_ points: [Vec2]) -> [Vec2] { points.map(viewport.toScreen) }
}
