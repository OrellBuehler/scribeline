import Foundation

public enum ScanImporter {
  public static func importScan(_ scan: ScannedRoom) throws(ScanImportError) -> ImportedScan {
    let walls = scan.all(.wall).filter { $0.start.distance(to: $0.end) > 1 }
    let floor = scan.all(.floor)
      .map { floor in (floor, simplify(floor.polygon.map(floor.plan))) }
      .filter { Polygon.isSimple($0.1) }
      .max { abs(Polygon.signedArea($0.1)) < abs(Polygon.signedArea($1.1)) }

    guard let outline = outline(walls: walls, floor: floor?.1) else { throw .noClosedOutline }

    let level = floor?.0.world(.zero).y ?? walls.map(\.bottom).min() ?? 0
    let alignment = align(outline.map(\.start), level: level)
    let corners = outline.map { alignment.toPlan($0.start) }
    let byID = Dictionary(walls.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    let typicalHeight = median(walls.map { $0.top - level }) ?? 2500

    var notes: [ScanNote] = []
    var shape = RoomDraft(corners: corners, walls: [])
    for (i, edge) in outline.enumerated() {
      guard let id = edge.wall, let wall = byID[id] else {
        let guess = WallDraft(height: typicalHeight, isGuessed: true)
        shape.walls.append(guess)
        notes.append(.guessedWall(guess.id))
        continue
      }
      let start = corners[i]
      let end = corners[(i + 1) % corners.count]
      let height = max(100, wall.top - level)
      var draft = WallDraft(id: id, height: height)
      let profile = profile(of: wall, from: start, to: end, alignment)
      if let first = profile.first, let last = profile.last {
        draft.startHeight = max(100, first.y)
        draft.endHeight = max(100, last.y)
        draft.heightBreaks = profile.dropFirst().dropLast().map { Vec2($0.x, max(100, $0.y)) }
      }
      shape.walls.append(draft)
      if wall.isCurved { notes.append(.curvedWall(id)) }
      if wall.isUncertain { notes.append(.uncertainWall(id)) }
    }

    let used = Set(shape.walls.map(\.id))
    let leftOut = walls.filter { !used.contains($0.id) }.count
    if leftOut > 0 { notes.append(.wallsLeftOut(leftOut)) }
    let lost = place(scan.all(.door, .window, .opening), in: &shape, alignment)
    if lost > 0 { notes.append(.openingsLeftOut(lost)) }
    guard !shape.isTooBig else { throw .noClosedOutline }
    return ImportedScan(shape: shape, notes: notes, alignment: alignment)
  }

  private static func outline(walls: [ScannedSurface], floor: [Vec2]?) -> [OutlineEdge]? {
    let builder = OutlineBuilder(segments: walls.map { ScannedSegment(id: $0.id, a: $0.start, b: $0.end) })
    func usable(_ edges: [OutlineEdge]?) -> [OutlineEdge]? {
      guard let edges, Polygon.isSimple(edges.map(\.start)) else { return nil }
      return edges
    }
    if let closed = usable(builder.outline(bridgingGaps: false)) {
      guard let floor else { return closed }
      let ratio = abs(Polygon.signedArea(closed.map(\.start)) / Polygon.signedArea(floor))
      if (0.8...1.25).contains(ratio) { return closed }
    }
    if let floor { return match(floor, to: builder.segments) }
    return usable(builder.outline(bridgingGaps: true))
  }

  private static func match(_ floor: [Vec2], to walls: [ScannedSegment]) -> [OutlineEdge] {
    let corners = Polygon.signedArea(floor) < 0 ? floor.reversed() : floor
    var candidates: [(overlap: Double, edge: Int, wall: UUID)] = []
    for i in corners.indices {
      let a = corners[i]
      let u = (corners[(i + 1) % corners.count] - a).normalized
      let length = a.distance(to: corners[(i + 1) % corners.count])
      for wall in walls where abs(u.cross(wall.direction)) < sin(.pi / 12) {
        let middle = (wall.a + wall.b) / 2 - a
        guard abs(u.cross(middle)) < 300 else { continue }
        let range = [u.dot(wall.a - a), u.dot(wall.b - a)].sorted()
        let overlap = min(range[1], length) - max(range[0], 0)
        if overlap > 0.5 * min(length, wall.length) { candidates.append((overlap, i, wall.id)) }
      }
    }
    var result = corners.map { OutlineEdge(wall: nil, start: $0) }
    var used = Set<UUID>()
    for c in candidates.sorted(by: { $0.overlap > $1.overlap }) where result[c.edge].wall == nil {
      if used.insert(c.wall).inserted { result[c.edge].wall = c.wall }
    }
    return result
  }

  static func simplify(_ p: [Vec2]) -> [Vec2] {
    var p = p
    var i = 0
    while p.count > 3, i < p.count {
      let a = p[(i + p.count - 1) % p.count]
      let b = p[(i + 1) % p.count]
      let span = b - a
      let off = span.length > 1 ? abs(span.cross(p[i] - a)) / span.length : 0
      if off < 5 || p[i].distance(to: b) < 5 {
        p.remove(at: i)
        i = max(0, i - 1)
      } else {
        i += 1
      }
    }
    return p
  }

  private static func align(_ corners: [Vec2], level: Double) -> ScanAlignment {
    let longest = corners.indices
      .map { corners[($0 + 1) % corners.count] - corners[$0] }
      .max { $0.length < $1.length } ?? Vec2(1, 0)
    let quarter = Double.pi / 2
    let rotation = (longest.angle / quarter).rounded() * quarter - longest.angle
    let turned = corners.map { $0.rotated(by: rotation) }
    let offset = Vec2(-(turned.map(\.x).min() ?? 0), -(turned.map(\.y).min() ?? 0))
    return ScanAlignment(rotation: rotation, offset: offset, floorLevel: level)
  }

  private static func profile(
    of wall: ScannedSurface, from start: Vec2, to end: Vec2, _ alignment: ScanAlignment
  ) -> [Vec2] {
    guard wall.polygon.count > 2 else { return [] }
    let u = (end - start).normalized
    let length = start.distance(to: end)
    let points = wall.polygon.map { p in
      let w = wall.world(p)
      return Vec2(u.dot(alignment.toPlan(Vec2(w.x, w.z)) - start), w.y - alignment.floorLevel)
    }
    var top: [Vec2] = []
    for x in points.map(\.x).sorted() where top.last.map({ x - $0.x > 5 }) ?? true {
      let heights = points.indices.compactMap { i -> Double? in
        let (a, b) = (points[i], points[(i + 1) % points.count])
        guard min(a.x, b.x) - 5 <= x, x <= max(a.x, b.x) + 5 else { return nil }
        if abs(b.x - a.x) <= 5 { return max(a.y, b.y) }
        return a.y + (b.y - a.y) * min(1, max(0, (x - a.x) / (b.x - a.x)))
      }
      if let y = heights.max() { top.append(Vec2(x, y)) }
    }
    guard top.count > 1, let low = top.map(\.y).min(), let high = top.map(\.y).max(), high - low > 20 else {
      return []
    }
    top[0].x = 0
    top[top.count - 1].x = length
    return top.enumerated().filter { i, p in
      i == 0 || i == top.count - 1 || (p.x > 1 && p.x < length - 1)
    }.map(\.element)
  }

  private static func place(
    _ openings: [ScannedSurface], in shape: inout RoomDraft, _ alignment: ScanAlignment
  ) -> Int {
    var lost = 0
    for surface in openings {
      let a = alignment.toPlan(surface.start)
      let b = alignment.toPlan(surface.end)
      guard let wall = wall(for: surface, a, b, in: shape) else {
        lost += 1
        continue
      }
      let start = shape.start(of: wall)
      let u = shape.direction(of: wall)
      let length = shape.length(of: wall)
      let range = [u.dot(a - start), u.dot(b - start)].sorted()
      let (from, to) = (max(0, range[0]), min(length, range[1]))
      guard to - from > 50 else {
        lost += 1
        continue
      }
      var sill = surface.bottom - alignment.floorLevel
      if sill < 50 { sill = 0 }
      let ceiling = min(shape.height(of: wall, at: from), shape.height(of: wall, at: to))
      let top = min(surface.top - alignment.floorLevel, max(ceiling, 100))
      guard top - sill > 50 else {
        lost += 1
        continue
      }
      shape.walls[wall].openings.append(OpeningDraft(
        id: surface.id,
        kind: surface.kind == .door ? .door : surface.kind == .window ? .window : .passage,
        offset: from, width: to - from, height: top - sill, sill: sill
      ))
    }
    for i in shape.walls.indices {
      let before = shape.walls[i].openings.count
      shape.walls[i].openings = withoutOverlaps(shape.walls[i].openings)
      lost += before - shape.walls[i].openings.count
    }
    return lost
  }

  private static func wall(for surface: ScannedSurface, _ a: Vec2, _ b: Vec2, in shape: RoomDraft) -> Int? {
    if let parent = surface.parent, let index = shape.index(of: parent) { return index }
    let middle = (a + b) / 2
    let direction = (b - a).normalized
    return shape.walls.indices
      .filter { i in
        let u = shape.direction(of: i)
        let along = u.dot(middle - shape.start(of: i))
        return abs(u.cross(direction)) < sin(.pi / 12) && along > 0 && along < shape.length(of: i)
      }
      .map { i in (i, abs(shape.direction(of: i).cross(middle - shape.start(of: i)))) }
      .filter { $0.1 < 300 }
      .min { $0.1 < $1.1 }?.0
  }

  private static func withoutOverlaps(_ openings: [OpeningDraft]) -> [OpeningDraft] {
    let ranked = openings.sorted {
      ($0.kind == .passage ? 1 : 0, -$0.width) < ($1.kind == .passage ? 1 : 0, -$1.width)
    }
    var kept: [OpeningDraft] = []
    for opening in ranked where !kept.contains(where: { $0.offset < opening.end && opening.offset < $0.end }) {
      kept.append(opening)
    }
    return kept.sorted { $0.offset < $1.offset }
  }

  private static func median(_ values: [Double]) -> Double? {
    values.isEmpty ? nil : values.sorted()[values.count / 2]
  }
}
