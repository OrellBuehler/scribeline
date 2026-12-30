import Foundation

public struct Vec2: Hashable, Sendable {
  public var x: Double
  public var y: Double

  public init(_ x: Double, _ y: Double) {
    self.x = x
    self.y = y
  }

  public static let zero = Vec2(0, 0)

  public init(angle: Double) {
    self.init(cos(angle), sin(angle))
  }

  public var length: Double { hypot(x, y) }
  public var angle: Double { atan2(y, x) }
  public var perpendicular: Vec2 { Vec2(-y, x) }

  public var normalized: Vec2 {
    let l = length
    return l > 0 ? self / l : .zero
  }

  public func dot(_ o: Vec2) -> Double { x * o.x + y * o.y }
  public func cross(_ o: Vec2) -> Double { x * o.y - y * o.x }
  public func distance(to o: Vec2) -> Double { (o - self).length }

  public func rotated(by angle: Double) -> Vec2 {
    Vec2(x * cos(angle) - y * sin(angle), x * sin(angle) + y * cos(angle))
  }

  public static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
  public static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
  public static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
  public static func / (a: Vec2, s: Double) -> Vec2 { Vec2(a.x / s, a.y / s) }
  public static func += (a: inout Vec2, b: Vec2) { a = a + b }
}

public func angleDifference(_ a: Double, _ b: Double) -> Double {
  var d = (a - b).truncatingRemainder(dividingBy: 2 * .pi)
  if d > .pi { d -= 2 * .pi }
  if d < -.pi { d += 2 * .pi }
  return d
}
