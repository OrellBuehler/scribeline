import Foundation

public struct DrawnOutline: Hashable, Sendable {
  public private(set) var corners: [Vec2] = []
  public private(set) var confirmed: [Double?] = []
  private var drawnEnd = Vec2.zero

  public init() {}

  public var lastLength: Double? { confirmed.last ?? nil }
  public var canClose: Bool { corners.count > 2 && Polygon.isSimple(corners) }

  public func snapped(_ point: Vec2, tolerance: Double) -> Vec2 {
    let grid = Vec2((point.x / 50).rounded() * 50, (point.y / 50).rounded() * 50)
    guard let last = corners.last, let first = corners.first else { return grid }
    if canClose, point.distance(to: first) < tolerance { return first }
    let step = Double.pi / 4
    let reach = point - last
    let angle = (reach.angle / step).rounded() * step
    var result = grid
    if abs(sin(angleDifference(reach.angle, angle))) * reach.length < tolerance {
      let u = Vec2(angle: angle)
      result = last + u * ((reach.dot(u) / 50).rounded() * 50)
      for axis in [Vec2(1, 0), Vec2(0, 1)] {
        if let x = Polygon.intersection(last, u, first, axis), x.distance(to: point) < tolerance {
          result = x
        }
      }
    }
    return Vec2((result.x * 10).rounded() / 10, (result.y * 10).rounded() / 10)
  }

  @discardableResult
  public mutating func add(_ point: Vec2) -> Bool {
    if canClose, point == corners[0] { return true }
    guard let last = corners.last else {
      corners.append(point)
      return false
    }
    guard corners.count < RoomDraft.mostWalls, last.distance(to: point) >= RoomDraft.minimumLength,
      !crosses(from: last, to: point)
    else { return false }
    corners.append(point)
    drawnEnd = point
    confirmed.append(nil)
    return false
  }

  @discardableResult
  public mutating func setLastLength(_ length: Double?) -> Bool {
    guard corners.count > 1 else { return true }
    corners[corners.count - 1] = drawnEnd
    confirmed[confirmed.count - 1] = nil
    guard let length, length >= RoomDraft.minimumLength else { return true }
    let from = corners[corners.count - 2]
    let end = from + (drawnEnd - from).normalized * length
    var open = self
    open.removeLast()
    guard !open.crosses(from: from, to: end) else { return false }
    corners[corners.count - 1] = end
    confirmed[confirmed.count - 1] = length
    return true
  }

  public mutating func removeLast() {
    _ = corners.popLast()
    _ = confirmed.popLast()
    drawnEnd = corners.last ?? .zero
  }

  public func room(height: Double) -> RoomDraft? {
    guard canClose else { return nil }
    var lengths = confirmed + [nil]
    var points = corners
    if Polygon.signedArea(points) < 0 {
      points.reverse()
      lengths = Array(lengths.dropLast().reversed()) + [nil]
    }
    return RoomDraft(
      corners: points,
      walls: lengths.map { WallDraft(confirmedLength: $0, height: height) }
    )
  }

  private func crosses(from a: Vec2, to b: Vec2) -> Bool {
    guard corners.count > 1 else { return false }
    if corners[0].distance(to: b) < RoomDraft.minimumLength { return true }
    let previous = corners[corners.count - 2]
    let back = (previous - a).normalized
    let ahead = (b - a).normalized
    if abs(back.cross(ahead)) < 1e-9, back.dot(ahead) > 0 { return true }
    return (0..<max(0, corners.count - 2)).contains { Polygon.segmentsTouch(a, b, corners[$0], corners[$0 + 1]) }
  }
}
