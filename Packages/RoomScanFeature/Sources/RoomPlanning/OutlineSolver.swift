import Foundation

public struct OutlineSolution: Equatable, Sendable {
  public var corners: [Vec2]
  public var largestTurn: Double
}

public enum OutlineConflict: Error, Hashable, Sendable {
  case tooFewWalls
  case doesNotClose(gap: Double)
  case wallsCross
}

public enum OutlineSolver {
  static let turnTolerance = 1.0 * .pi / 180
  static let maxAmplification = 4.0
  static let storedTolerance = RoomDraft.tolerance

  public static func solve(
    corners: [Vec2], confirmed: [Double?], tolerance: Double = 1e-6
  ) throws(OutlineConflict) -> OutlineSolution {
    let n = corners.count
    guard n > 2, confirmed.count == n else { throw .tooFewWalls }
    let edges = (0..<n).map { corners[($0 + 1) % n] - corners[$0] }
    let lengths = edges.map(\.length)
    if zip(lengths, confirmed).allSatisfy({ $1 == nil || abs($0 - $1!) < tolerance }) {
      return OutlineSolution(corners: corners, largestTurn: 0)
    }
    return try solve(angles: edges.map(\.angle), lengths: lengths, confirmed: confirmed, around: corners)
  }

  static func solve(
    angles: [Double], lengths: [Double], confirmed: [Double?], around corners: [Vec2]
  ) throws(OutlineConflict) -> OutlineSolution {
    let n = angles.count
    let start = (0..<n).map { confirmed[$0] ?? lengths[$0] }
    let gap = 2 * start.max()! - start.reduce(0, +)
    if confirmed.allSatisfy({ $0 != nil }), gap > 0 { throw .doesNotClose(gap: gap) }

    guard let solved = keepingAngles(start, angles, confirmed) ?? turningWalls(start, angles, confirmed) else {
      let open = (0..<n).reduce(Vec2.zero) { $0 + Vec2(angle: angles[$1]) * start[$1] }
      throw .doesNotClose(gap: open.length)
    }

    var result = [Vec2.zero]
    for i in 0..<(n - 1) {
      result.append(result[i] + Vec2(angle: solved.angles[i]) * solved.lengths[i])
    }
    let shift = (corners.reduce(.zero, +) - result.reduce(.zero, +)) / Double(n)
    result = result.map { $0 + shift }
    guard Polygon.isSimple(result), Polygon.signedArea(result) * Polygon.signedArea(corners) > 0 else {
      throw .wallsCross
    }
    let largestTurn = zip(solved.angles, angles).map { abs($0 - $1) }.max() ?? 0
    return OutlineSolution(corners: result, largestTurn: largestTurn)
  }

  private typealias State = (lengths: [Double], angles: [Double])

  private static func keepingAngles(_ start: [Double], _ angles: [Double], _ confirmed: [Double?]) -> State? {
    let directions = angles.map { Vec2(angle: $0) }
    let open = zip(directions, start).reduce(Vec2.zero) { $0 + $1.0 * $1.1 }
    var a = Matrix2()
    for i in start.indices where confirmed[i] == nil { a.add(directions[i], weight: start[i]) }
    guard let lambda = a.solve(open * -1) else { return nil }
    var lengths = start
    for i in start.indices where confirmed[i] == nil {
      let change = start[i] * directions[i].dot(lambda)
      guard abs(change) <= maxAmplification * open.length else { return nil }
      lengths[i] += change
      guard lengths[i] > 0.05 * start[i] else { return nil }
    }
    let rest = zip(directions, lengths).reduce(Vec2.zero) { $0 + $1.0 * $1.1 }
    return rest.length < 1e-6 ? (lengths, angles) : nil
  }

  private static func turningWalls(_ start: [Double], _ angles: [Double], _ confirmed: [Double?]) -> State? {
    let n = start.count
    let lengthWeight = (0..<n).map { confirmed[$0] == nil ? pow(0.03 * start[$0] + 10, 2) : 0 }
    let turnWeight = turnTolerance * turnTolerance
    var lengths = start
    var turned = angles
    for _ in 0..<100 {
      let u = turned.map { Vec2(angle: $0) }
      var a = Matrix2()
      var residual = Vec2.zero
      for i in 0..<n {
        let side = u[i].perpendicular * lengths[i]
        a.add(u[i], weight: lengthWeight[i])
        a.add(side, weight: turnWeight)
        residual += u[i] * lengths[i] + u[i] * (start[i] - lengths[i]) + side * (angles[i] - turned[i])
      }
      guard let lambda = a.solve(residual * -1) else { return nil }
      var step = 0.0
      for i in 0..<n {
        let length = start[i] + lengthWeight[i] * u[i].dot(lambda)
        let angle = angles[i] + turnWeight * lengths[i] * u[i].perpendicular.dot(lambda)
        step = max(step, abs(length - lengths[i]), abs(angle - turned[i]) * lengths[i])
        lengths[i] = length
        turned[i] = angle
      }
      guard step.isFinite, lengths.allSatisfy({ $0 > 0 }) else { return nil }
      if step < 1e-9 * max(1, start.max()!) {
        let open = zip(turned, lengths).reduce(Vec2.zero) { $0 + Vec2(angle: $1.0) * $1.1 }
        return open.length < 1e-3 ? (lengths, turned) : nil
      }
    }
    return nil
  }
}

private struct Matrix2 {
  var xx = 0.0
  var xy = 0.0
  var yy = 0.0

  mutating func add(_ v: Vec2, weight: Double) {
    xx += weight * v.x * v.x
    xy += weight * v.x * v.y
    yy += weight * v.y * v.y
  }

  func solve(_ b: Vec2) -> Vec2? {
    let mean = (xx + yy) / 2
    guard mean > 0 else { return b.length < 1e-9 ? .zero : nil }
    let spread = hypot((xx - yy) / 2, xy)
    let major = Vec2(angle: atan2(2 * xy, xx - yy) / 2)
    let minor = major.perpendicular
    let (large, small) = (mean + spread, mean - spread)
    var result = major * (major.dot(b) / large)
    if small > 1e-9 * large {
      result += minor * (minor.dot(b) / small)
    } else if abs(minor.dot(b)) > 1e-6 {
      return nil
    }
    return result
  }
}
