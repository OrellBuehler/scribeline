import Foundation

public enum Polygon {
  static let tolerance = 1e-6

  public static func signedArea(_ p: [Vec2]) -> Double {
    guard p.count > 2 else { return 0 }
    return p.indices.reduce(0) { $0 + p[$1].cross(p[($1 + 1) % p.count]) } / 2
  }

  public static func centroid(_ p: [Vec2]) -> Vec2 {
    let area = signedArea(p)
    guard abs(area) > 1e-9, let origin = p.first else {
      return p.isEmpty ? .zero : p.reduce(.zero, +) / Double(p.count)
    }
    var sum = Vec2.zero
    for i in p.indices {
      let a = p[i] - origin
      let b = p[(i + 1) % p.count] - origin
      sum += (a + b) * a.cross(b)
    }
    return origin + sum / (6 * area)
  }

  public static func contains(_ p: [Vec2], _ q: Vec2) -> Bool {
    var inside = false
    for i in p.indices {
      let a = p[i]
      let b = p[(i + 1) % p.count]
      if (a.y > q.y) != (b.y > q.y), q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x {
        inside.toggle()
      }
    }
    return inside
  }

  public static func isSimple(_ p: [Vec2]) -> Bool {
    let n = p.count
    guard n > 2 else { return false }
    for i in 0..<n {
      let a = p[i], b = p[(i + 1) % n]
      guard a.distance(to: b) > 1e-6 else { return false }
      let next = p[(i + 2) % n]
      let back = (b - a).normalized
      let forward = (next - b).normalized
      if abs(back.cross(forward)) < 1e-9, back.dot(forward) < 0 { return false }
      for j in (i + 1)..<n where j != i + 1 && (j + 1) % n != i {
        if segmentsTouch(a, b, p[j], p[(j + 1) % n]) { return false }
      }
    }
    return true
  }

  static func segmentsTouch(_ a: Vec2, _ b: Vec2, _ c: Vec2, _ d: Vec2) -> Bool {
    func side(_ p: Vec2, _ q: Vec2, _ r: Vec2) -> Int {
      let v = (q - p).normalized.cross(r - p)
      return abs(v) < tolerance ? 0 : (v > 0 ? 1 : -1)
    }
    func within(_ p: Vec2, _ q: Vec2, _ r: Vec2) -> Bool {
      min(p.x, q.x) - tolerance <= r.x && r.x <= max(p.x, q.x) + tolerance
        && min(p.y, q.y) - tolerance <= r.y && r.y <= max(p.y, q.y) + tolerance
    }
    let s1 = side(a, b, c), s2 = side(a, b, d), s3 = side(c, d, a), s4 = side(c, d, b)
    if s1 * s2 < 0, s3 * s4 < 0 { return true }
    return (s1 == 0 && within(a, b, c)) || (s2 == 0 && within(a, b, d))
      || (s3 == 0 && within(c, d, a)) || (s4 == 0 && within(c, d, b))
  }

  public static func intersection(_ a: Vec2, _ u: Vec2, _ b: Vec2, _ v: Vec2) -> Vec2? {
    let det = u.cross(v)
    guard abs(det) > 1e-9 * u.length * v.length else { return nil }
    return a + u * ((b - a).cross(v) / det)
  }

  public static func triangulate(_ p: [Vec2]) -> [Int] {
    guard p.count > 2 else { return [] }
    var ring = Array(p.indices)
    if signedArea(p) < 0 { ring.reverse() }
    var triangles: [Int] = []
    while ring.count > 3 {
      guard let ear = ring.indices.first(where: { isEar(p, ring, $0) }) else { return triangles }
      let n = ring.count
      let (a, b, c) = (ring[(ear + n - 1) % n], ring[ear], ring[(ear + 1) % n])
      if turn(p[a], p[b], p[c]) > tolerance { triangles += [a, b, c] }
      ring.remove(at: ear)
    }
    return triangles + ring
  }

  private static func turn(_ a: Vec2, _ b: Vec2, _ c: Vec2) -> Double {
    (b - a).cross(c - b) / max((b - a).length, (c - b).length, tolerance)
  }

  private static func isEar(_ p: [Vec2], _ ring: [Int], _ i: Int) -> Bool {
    let n = ring.count
    let (ia, ib, ic) = (ring[(i + n - 1) % n], ring[i], ring[(i + 1) % n])
    let (a, b, c) = (p[ia], p[ib], p[ic])
    let turn = turn(a, b, c)
    if turn < -tolerance { return false }
    if turn <= tolerance { return true }
    return !ring.contains { k in
      guard k != ia, k != ib, k != ic else { return false }
      let q = p[k]
      return (b - a).cross(q - a) >= -1e-9 && (c - b).cross(q - b) >= -1e-9 && (a - c).cross(q - c) >= -1e-9
    }
  }
}
