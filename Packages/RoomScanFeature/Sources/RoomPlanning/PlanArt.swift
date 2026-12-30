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
    case text(Label)
  }

  public struct Label: Hashable, Sendable {
    public let text: String
    public let center: Vec2
    public var angle = 0.0
    public let size: Double
    public let ink: Ink
  }

  public struct Dimension: Hashable, Sendable {
    public let lines: [Item]
    public let label: Label
    public let room: Double
    public let mostRoom: Double
  }

  public static let wallThickness = 7.0

  public private(set) var items: [Item] = []
  public private(set) var dimensions: [Dimension] = []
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
      items.append(.text(Label(
        text: PlanLabels.letter(i), center: middle + inward * (size * 0.75 + 5), size: size,
        ink: isActive ? .activeText : .secondary
      )))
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
      let corners = corners(seenFrom: i)
      let beside = Self.wallThickness + 11
      let textDepth = textSize * 1.2 + 5
      let gap = gap(inFrontOf: i, corners)
      guard gap * viewport.scale > beside + textDepth else { continue }
      let turns = [draft.previous(i), draft.next(i)].map { outwardTurn(of: $0, corners) }
      let isAtInnerCorner = turns.contains { $0 != .none }
      let staysByTheWall = gap < .infinity || turns.contains(.slanted) || min(abs(outward.x), abs(outward.y)) > 0.1
      let isMovedOut = isAtInnerCorner && !staysByTheWall
      let isInside = isAtInnerCorner && staysByTheWall
      let distance = beside + (isMovedOut ? distanceToTheEdge(from: i) * viewport.scale : 0)
      let feet = [draft.start(of: i), draft.end(of: i)].map(viewport.toScreen)
      let isTight = isInside || gap * viewport.scale < 2 * (beside + textDepth)
      let insets = turns.map { !isInside || $0 == .none ? 0 : $0 == .slanted ? beside : Self.wallThickness }
      guard feet[0].distance(to: feet[1]) - insets.reduce(0, +) >= 12 else { continue }
      let ends = [feet[0] + direction * insets[0], feet[1] - direction * insets[1]].map { $0 + outward * distance }
      let length = ends[0].distance(to: ends[1])
      var lines = [Item.line(ends, ink, width: 1.5, isDashed: !isConfirmed)]
      for (foot, end) in zip(feet, ends) {
        lines.append(.line([end - outward * 4, end + outward * 4], ink, width: 1.5, isDashed: false))
        guard isMovedOut else { continue }
        let along = foot == feet[0] ? 0 : draft.length(of: i)
        let clear = corners.filter { abs($0.x - along) < slack }.map(\.y).max() ?? 0
        let start = min(clear * viewport.scale + Self.wallThickness + 3, distance)
        lines.append(.line([foot + outward * start, end], ink, width: 0.5, isDashed: false))
      }
      dimensions.append(Dimension(
        lines: lines,
        label: Label(
          text: text(row),
          center: (ends[0] + ends[1]) / 2 + outward * (textSize * 0.6 + 5),
          angle: Self.readable(direction.angle),
          size: textSize,
          ink: isActive ? .activeText : isConfirmed ? .text : .secondary
        ),
        room: isTight ? 0 : length,
        mostRoom: isTight ? length : 2 * length
      ))
    }
  }

  private var slack: Double { 3 / viewport.scale }

  private func corners(seenFrom wall: Int) -> [Vec2] {
    let (start, along) = (draft.start(of: wall), draft.direction(of: wall))
    return draft.corners.map { Vec2(($0 - start).dot(along), -($0 - start).dot(along.perpendicular)) }
  }

  private enum Turn { case none, slanted, square }

  private func outwardTurn(of wall: Int, _ corners: [Vec2]) -> Turn {
    let rise = max(corners[wall].y, corners[draft.next(wall)].y) / draft.length(of: wall)
    return rise > 0.95 ? .square : rise > 0.6 ? .slanted : .none
  }

  private func gap(inFrontOf wall: Int, _ corners: [Vec2]) -> Double {
    corners.indices.compactMap { i in
      let (a, b) = (corners[i], corners[draft.next(i)])
      let (low, high) = (max(min(a.x, b.x), slack), min(max(a.x, b.x), draft.length(of: wall) - slack))
      guard low < high else { return nil }
      let y = a.y + (b.y - a.y) * ((low + high) / 2 - a.x) / (b.x - a.x)
      return y > slack ? y : nil
    }.min() ?? .infinity
  }

  private func distanceToTheEdge(from wall: Int) -> Double {
    let outward = draft.direction(of: wall).perpendicular * -1
    let (low, high) = draft.bounds
    let corners = [draft.start(of: wall), draft.end(of: wall)]
    let distances = abs(outward.x) > abs(outward.y)
      ? corners.map { outward.x > 0 ? high.x - $0.x : $0.x - low.x }
      : corners.map { outward.y > 0 ? high.y - $0.y : $0.y - low.y }
    return distances.min() ?? 0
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
