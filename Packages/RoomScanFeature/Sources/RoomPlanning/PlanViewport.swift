import Foundation

public struct PlanViewport: Hashable, Sendable {
  public var scale: Double
  public var offset: Vec2

  public init(scale: Double, offset: Vec2) {
    self.scale = scale
    self.offset = offset
  }

  public init(fitting bounds: (min: Vec2, max: Vec2), in size: Vec2, padding: Double) {
    let extent = bounds.max - bounds.min
    let available = Vec2(max(size.x - 2 * padding, 1), max(size.y - 2 * padding, 1))
    scale = min(available.x / max(extent.x, 1), available.y / max(extent.y, 1))
    offset = size / 2 - (bounds.min + bounds.max) / 2 * scale
  }

  public func toScreen(_ p: Vec2) -> Vec2 { p * scale + offset }
  public func toPlan(_ p: Vec2) -> Vec2 { (p - offset) / scale }

  public func zoomed(by factor: Double, around anchor: Vec2, limits: ClosedRange<Double>) -> PlanViewport {
    let target = min(max(scale * factor, limits.lowerBound), limits.upperBound)
    return PlanViewport(scale: target, offset: anchor - toPlan(anchor) * target)
  }

  public func panned(by distance: Vec2) -> PlanViewport {
    PlanViewport(scale: scale, offset: offset + distance)
  }

  public func filled(with picture: Vec2, in size: Vec2) -> PlanViewport {
    func inside(_ offset: Double, _ length: Double, _ available: Double) -> Double {
      length <= available ? (available - length) / 2 : min(max(offset, available - length), 0)
    }
    return PlanViewport(
      scale: scale,
      offset: Vec2(inside(offset.x, picture.x * scale, size.x), inside(offset.y, picture.y * scale, size.y))
    )
  }
}

public enum PlanSelection: Hashable, Sendable {
  case wall(UUID)
  case corner(UUID)
  case opening(UUID)
}

extension RoomDraft {
  public func cornerIndex(_ selection: PlanSelection) -> Int? {
    if case .corner(let wall) = selection { index(of: wall) } else { nil }
  }

  public func contains(_ selection: PlanSelection) -> Bool {
    switch selection {
    case .wall(let id), .corner(let id): index(of: id) != nil
    case .opening(let id): opening(id) != nil
    }
  }

  public func selection(at point: Vec2, tolerance: Double) -> PlanSelection? {
    if let corner = corners.indices.min(by: { corners[$0].distance(to: point) < corners[$1].distance(to: point) }),
      corners[corner].distance(to: point) < tolerance * 0.7
    {
      return .corner(walls[corner].id)
    }
    var best: (distance: Double, selection: PlanSelection)?
    for i in walls.indices {
      let along = direction(of: i).dot(point - start(of: i))
      let clamped = min(max(along, 0), length(of: i))
      let distance = self.point(on: i, at: clamped).distance(to: point)
      guard distance < tolerance, distance < best?.distance ?? .infinity else { continue }
      let opening = walls[i].openings.first { $0.offset <= along && along <= $0.end }
      best = (distance, opening.map { .opening($0.id) } ?? .wall(walls[i].id))
    }
    return best?.selection
  }
}
