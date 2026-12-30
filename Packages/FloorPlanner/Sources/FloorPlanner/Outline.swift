import Foundation
import ScribelineCore

struct Point: Hashable, Sendable {
  var x: Double
  var y: Double

  static func + (a: Point, b: Point) -> Point { Point(x: a.x + b.x, y: a.y + b.y) }
  static func - (a: Point, b: Point) -> Point { Point(x: a.x - b.x, y: a.y - b.y) }
  static func * (a: Point, s: Double) -> Point { Point(x: a.x * s, y: a.y * s) }

  var length: Double { (x * x + y * y).squareRoot() }

  func dot(_ other: Point) -> Double { x * other.x + y * other.y }
  func cross(_ other: Point) -> Double { x * other.y - y * other.x }

  func rotated(by degrees: Double) -> Point {
    let radians = degrees * .pi / 180
    let c = cos(radians)
    let s = sin(radians)
    return Point(x: x * c - y * s, y: x * s + y * c)
  }
}

extension Point {
  init(_ point: RoomPoint) {
    self.init(x: point.x.millimeters, y: point.y.millimeters)
  }
}

let tolerance = 1e-6

struct Outline: Hashable, Sendable {
  let points: [Point]

  init(_ points: [Point]) throws(FloorPlanError) {
    let cleaned = Self.withoutRedundantPoints(points)
    guard cleaned.count >= 3, Self.isSimple(cleaned) else { throw FloorPlanError.invalidOutline }
    let area = Self.signedArea(cleaned)
    guard abs(area) > 1 else { throw FloorPlanError.invalidOutline }
    self.points = area > 0 ? cleaned : cleaned.reversed()
  }

  private init(trusted points: [Point]) {
    self.points = points
  }

  var area: Double { Self.signedArea(points) }

  var longestWallAngle: Double {
    let longest = Self.edges(points).max { ($0.1 - $0.0).length < ($1.1 - $1.0).length - tolerance }!
    let wall = longest.1 - longest.0
    let degrees = atan2(wall.y, wall.x) * 180 / .pi
    let folded = degrees.truncatingRemainder(dividingBy: 180)
    return folded < -tolerance ? folded + 180 : abs(folded)
  }

  func rotated(by degrees: Double) -> Outline {
    Outline(trusted: points.map { $0.rotated(by: degrees) })
  }

  var xRange: ClosedRange<Double> { points.map(\.x).min()!...points.map(\.x).max()! }
  var yRange: ClosedRange<Double> { points.map(\.y).min()!...points.map(\.y).max()! }

  func inset(by distance: Double) throws(FloorPlanError) -> Outline {
    guard distance > 0 else { return self }
    var lines = Self.edges(points).map { start, end in
      let direction = (end - start) * (1 / (end - start).length)
      let normal = Point(x: -direction.y, y: direction.x)
      return (origin: start + normal * distance, direction: direction)
    }

    while lines.count >= 3 {
      let count = lines.count
      var corners: [Point] = []
      var closedNiche: Int?
      for i in lines.indices {
        let a = lines[(i + count - 1) % count]
        let b = lines[i]
        let cross = a.direction.cross(b.direction)
        if abs(cross) > 1e-9 {
          let t = (b.origin - a.origin).cross(b.direction) / cross
          corners.append(a.origin + a.direction * t)
        } else if a.direction.dot(b.direction) < 0 {
          closedNiche = i
          break
        } else if abs((b.origin - a.origin).cross(a.direction)) < 0.01 {
          corners.append(b.origin)
        } else {
          throw FloorPlanError.tooNarrow
        }
      }
      if let closedNiche {
        let previous = (closedNiche + count - 1) % count
        lines.remove(at: max(closedNiche, previous))
        lines.remove(at: min(closedNiche, previous))
        continue
      }
      let lengths = lines.indices.map { i in
        (corners[(i + 1) % count] - corners[i]).dot(lines[i].direction)
      }
      let shortest = lengths.indices.min { lengths[$0] < lengths[$1] }!
      if lengths[shortest] < -tolerance {
        lines.remove(at: shortest)
        continue
      }
      let result = Outline(trusted: Self.withoutRedundantPoints(corners))
      guard result.points.count >= 3, result.area > 1, Self.isSimple(result.points) else { break }
      return result
    }
    throw FloorPlanError.tooNarrow
  }

  struct Span: Hashable, Sendable {
    var range: ClosedRange<Double>
    var area: Double

    var length: Double { range.upperBound - range.lowerBound }
  }

  func spans(from bottom: Double, to top: Double) -> [Span] {
    struct Cell {
      var floor: ClosedRange<Double>
      var ceiling: ClosedRange<Double>
      var group: Int
    }

    let edges = Self.edges(points).filter { abs($0.0.y - $0.1.y) > tolerance }
    let levels = ([bottom, top] + points.map(\.y)).filter { $0 >= bottom && $0 <= top }.sorted()

    func x(on edge: (Point, Point), at y: Double) -> Double {
      edge.0.x + (edge.1.x - edge.0.x) * (y - edge.0.y) / (edge.1.y - edge.0.y)
    }

    var spans: [Int: Span] = [:]
    var below: [Cell] = []
    var nextGroup = 0
    var low = bottom
    for high in levels where high - low > tolerance {
      let middle = (low + high) / 2
      let walls =
        edges
        .filter { min($0.0.y, $0.1.y) < middle && max($0.0.y, $0.1.y) > middle }
        .sorted { x(on: $0, at: middle) < x(on: $1, at: middle) }
      var cells: [Cell] = []
      for i in stride(from: 0, to: walls.count - 1, by: 2) {
        let floor = Self.range(x(on: walls[i], at: low), x(on: walls[i + 1], at: low))
        let ceiling = Self.range(x(on: walls[i], at: high), x(on: walls[i + 1], at: high))
        cells.append(Cell(floor: floor, ceiling: ceiling, group: nextGroup))
        let widths = floor.upperBound - floor.lowerBound + ceiling.upperBound - ceiling.lowerBound
        spans[nextGroup] = Span(range: Self.union(floor, ceiling), area: widths / 2 * (high - low))
        nextGroup += 1
      }
      for i in cells.indices {
        for j in below.indices where Self.overlap(cells[i].floor, below[j].ceiling) > tolerance {
          let kept = cells[i].group
          let merged = below[j].group
          guard kept != merged else { continue }
          let other = spans.removeValue(forKey: merged)!
          spans[kept]!.range = Self.union(spans[kept]!.range, other.range)
          spans[kept]!.area += other.area
          for k in cells.indices where cells[k].group == merged { cells[k].group = kept }
          for k in below.indices where below[k].group == merged { below[k].group = kept }
        }
      }
      below = cells
      low = high
    }
    return spans.values.sorted { ($0.range.lowerBound, $0.length) < ($1.range.lowerBound, $1.length) }
  }

  private static func range(_ a: Double, _ b: Double) -> ClosedRange<Double> { min(a, b)...max(a, b) }

  private static func union(_ a: ClosedRange<Double>, _ b: ClosedRange<Double>) -> ClosedRange<Double> {
    min(a.lowerBound, b.lowerBound)...max(a.upperBound, b.upperBound)
  }

  private static func overlap(_ a: ClosedRange<Double>, _ b: ClosedRange<Double>) -> Double {
    min(a.upperBound, b.upperBound) - max(a.lowerBound, b.lowerBound)
  }

  private static func edges(_ points: [Point]) -> [(Point, Point)] {
    points.indices.map { (points[$0], points[($0 + 1) % points.count]) }
  }

  private static func signedArea(_ points: [Point]) -> Double {
    edges(points).reduce(0) { $0 + $1.0.cross($1.1) } / 2
  }

  private static func withoutRedundantPoints(_ points: [Point]) -> [Point] {
    var result = points
    var i = 0
    while result.count >= 3, i < result.count {
      let previous = result[(i + result.count - 1) % result.count]
      let next = result[(i + 1) % result.count]
      let before = result[i] - previous
      let after = next - result[i]
      let straight = abs(before.cross(after)) <= 1e-9 * before.length * after.length && before.dot(after) >= 0
      if before.length < tolerance || straight {
        result.remove(at: i)
        i = max(i - 1, 0)
      } else {
        i += 1
      }
    }
    return result
  }

  private static func isSimple(_ points: [Point]) -> Bool {
    let edges = edges(points)
    for i in edges.indices {
      let next = (i + 1) % edges.count
      let a = edges[i].1 - edges[i].0
      let b = edges[next].1 - edges[next].0
      if abs(a.cross(b)) <= 1e-9 * a.length * b.length, a.dot(b) < 0 { return false }
      for j in edges.indices where j > i + 1 && !(i == 0 && j == edges.count - 1) {
        if intersects(edges[i], edges[j]) { return false }
      }
    }
    return true
  }

  private static func intersects(_ a: (Point, Point), _ b: (Point, Point)) -> Bool {
    func side(_ line: (Point, Point), _ point: Point) -> Double {
      let cross = (line.1 - line.0).cross(point - line.0) / (line.1 - line.0).length
      return abs(cross) < tolerance ? 0 : cross
    }
    func contains(_ line: (Point, Point), _ point: Point) -> Bool {
      let direction = line.1 - line.0
      let t = (point - line.0).dot(direction) / direction.dot(direction)
      return t >= 0 && t <= 1
    }
    let a0 = side(b, a.0)
    let a1 = side(b, a.1)
    let b0 = side(a, b.0)
    let b1 = side(a, b.1)
    if a0 * a1 < 0, b0 * b1 < 0 { return true }
    return (a0 == 0 && contains(b, a.0)) || (a1 == 0 && contains(b, a.1))
      || (b0 == 0 && contains(a, b.0)) || (b1 == 0 && contains(a, b.1))
  }
}
