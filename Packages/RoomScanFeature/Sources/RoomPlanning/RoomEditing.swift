import Foundation
import ScribelineStore

public enum RoomEditError: Error, Hashable, Sendable {
  case conflict(OutlineConflict)
  case openingDoesNotFit(UUID)
  case openingsOverlap
  case tooSmall
  case tooLarge
  case tooMany
  case tooFewCorners
}

public enum WallEnd: Sendable {
  case start, end
}

extension RoomDraft {
  public static let minimumLength = 10.0
  static let greatestLength = 1_000_000.0
  static let tolerance = 0.2

  @discardableResult
  public mutating func setLength(
    _ length: Double?, of wall: Int, tolerance: Double = 1e-6
  ) throws(RoomEditError) -> OutlineSolution {
    if let length, length < Self.minimumLength { throw .tooSmall }
    var next = self
    next.walls[wall].confirmedLength = length
    if length != nil { next.walls[wall].isGuessed = false }
    let solution = try next.settle(tolerance: tolerance)
    self = next
    return solution
  }

  @discardableResult
  public mutating func settle(tolerance: Double = 1e-6) throws(RoomEditError) -> OutlineSolution {
    let solution: OutlineSolution
    do {
      solution = try OutlineSolver.solve(
        corners: corners, confirmed: walls.map(\.confirmedLength), tolerance: tolerance
      )
    } catch {
      throw .conflict(error)
    }
    try replaceCorners(solution.corners)
    return solution
  }

  public mutating func replaceCorners(_ new: [Vec2]) throws(RoomEditError) {
    let old = walls.indices.map { length(of: $0) }
    var next = self
    next.corners = new
    for i in walls.indices {
      let length = next.length(of: i)
      guard abs(length - old[i]) > 1e-6 else { continue }
      let ratio = length / max(old[i], 1e-6)
      next.walls[i].heightBreaks = walls[i].heightBreaks.map { Vec2($0.x * ratio, $0.y) }
      next.walls[i].openings = try fitted(walls[i].openings, ratio: ratio, length: length)
    }
    self = next
  }

  private func fitted(
    _ openings: [OpeningDraft], ratio: Double, length: Double
  ) throws(RoomEditError) -> [OpeningDraft] {
    let result = try fitted(openings, ratio: ratio, length: length, narrowing: 1)
    guard result.overlap, !openings.overlap else { return result }
    let narrow = try fitted(openings, ratio: ratio, length: length, narrowing: min(ratio, 1))
    if narrow.overlap { throw .openingsOverlap }
    return narrow
  }

  private func fitted(
    _ openings: [OpeningDraft], ratio: Double, length: Double, narrowing: Double
  ) throws(RoomEditError) -> [OpeningDraft] {
    try openings.map { opening throws(RoomEditError) in
      let center = (opening.offset + opening.width / 2) * ratio
      var opening = opening
      if !opening.confirmed.contains(.width) { opening.width *= narrowing }
      if !opening.confirmed.contains(.offset) {
        opening.offset = max(0, min(center - opening.width / 2, length - opening.width))
      }
      if opening.end > length + 0.05 {
        guard !opening.confirmed.contains(.width), length - opening.offset > 50 else {
          throw .openingDoesNotFit(opening.id)
        }
        opening.width = length - opening.offset
      }
      return opening
    }
  }

  public mutating func setHeight(_ height: Double, of wall: Int) throws(RoomEditError) {
    var next = self
    next.walls[wall].heightBreaks = []
    next.walls[wall].endHeight = height
    try next.setHeight(height, at: .start, of: wall)
    self = next
  }

  public mutating func setHeight(_ height: Double, at end: WallEnd, of wall: Int) throws(RoomEditError) {
    guard height >= 100 else { throw .tooSmall }
    var next = self
    switch end {
    case .start: next.walls[wall].startHeight = height
    case .end: next.walls[wall].endHeight = height
    }
    for i in walls[wall].openings.indices {
      let opening = walls[wall].openings[i]
      let ceiling = next.height(of: wall, at: opening.offset + opening.width / 2)
      guard opening.sill + opening.height > ceiling + Self.tolerance else { continue }
      guard opening.confirmed.isDisjoint(with: [.height, .sill]), ceiling - opening.sill > 50 else {
        throw .openingDoesNotFit(opening.id)
      }
      next.walls[wall].openings[i].height = ceiling - opening.sill
    }
    self = next
  }

  public func canMove(corner: Int) -> Bool {
    walls[corner].confirmedLength == nil || walls[previous(corner)].confirmedLength == nil
  }

  public func canMove(wall: Int) -> Bool {
    walls[previous(wall)].confirmedLength == nil && walls[next(wall)].confirmedLength == nil
  }

  public func moving(corner: Int, to target: Vec2) -> RoomDraft? {
    guard canMove(corner: corner) else { return nil }
    var point = target
    let before = previous(corner)
    if let length = walls[before].confirmedLength {
      point = corners[before] + (target - corners[before]).normalized * length
    } else if let length = walls[corner].confirmedLength {
      point = end(of: corner) + (target - end(of: corner)).normalized * length
    }
    var new = corners
    new[corner] = point
    return accepting(new)
  }

  public func moving(wall: Int, by distance: Double) -> RoomDraft? {
    guard canMove(wall: wall) else { return nil }
    let u = direction(of: wall)
    let shift = u.perpendicular * distance
    var a = start(of: wall) + shift
    var b = end(of: wall) + shift
    if walls[wall].confirmedLength == nil {
      let before = direction(of: previous(wall))
      let after = direction(of: next(wall))
      if abs(before.cross(u)) > 0.3, abs(after.cross(u)) > 0.3 {
        a = Polygon.intersection(a, u, start(of: wall), before) ?? a
        b = Polygon.intersection(b, u, end(of: wall), after) ?? b
      }
    }
    var new = corners
    new[wall] = a
    new[next(wall)] = b
    return accepting(new)
  }

  private func accepting(_ new: [Vec2]) -> RoomDraft? {
    guard Polygon.isSimple(new), Polygon.signedArea(new) * Polygon.signedArea(corners) > 0 else { return nil }
    var result = self
    guard (try? result.replaceCorners(new)) != nil,
       result.walls.indices.allSatisfy({ result.length(of: $0) >= Self.minimumLength }) else { return nil }
    return result
  }

  public func snapped(_ point: Vec2, corner: Int, tolerance: Double) -> Vec2 {
    var result = Vec2((point.x / 10).rounded() * 10, (point.y / 10).rounded() * 10)
    let others = corners.indices.filter { $0 != corner }.map { corners[$0] }
    if let x = others.map(\.x).min(by: { abs($0 - point.x) < abs($1 - point.x) }), abs(x - point.x) < tolerance {
      result.x = x
    }
    if let y = others.map(\.y).min(by: { abs($0 - point.y) < abs($1 - point.y) }), abs(y - point.y) < tolerance {
      result.y = y
    }
    return result
  }

  @discardableResult
  public mutating func split(wall: Int, at offset: Double) throws(RoomEditError) -> Int {
    let length = length(of: wall)
    guard offset >= Self.minimumLength, length - offset >= Self.minimumLength else { throw .tooSmall }
    let height = height(of: wall, at: offset)
    var first = walls[wall]
    var second = walls[wall]
    second.id = UUID()
    first.confirmedLength = nil
    second.confirmedLength = nil
    first.endHeight = height
    first.heightBreaks.removeAll { $0.x >= offset }
    second.startHeight = height
    second.heightBreaks = second.heightBreaks.filter { $0.x > offset }.map { Vec2($0.x - offset, $0.y) }
    first.openings = []
    second.openings = []
    for var opening in walls[wall].openings {
      if opening.offset + opening.width / 2 < offset {
        opening.width = min(opening.width, offset - opening.offset)
        first.openings.append(opening)
      } else {
        let start = max(0, opening.offset - offset)
        opening.width = opening.end - offset - start
        opening.offset = start
        opening.confirmed.remove(.offset)
        second.openings.append(opening)
      }
    }
    corners.insert(point(on: wall, at: offset), at: wall + 1)
    walls[wall] = first
    walls.insert(second, at: wall + 1)
    return wall + 1
  }

  public mutating func remove(corner: Int) throws(RoomEditError) {
    guard corners.count > 3 else { throw .tooFewCorners }
    let before = previous(corner)
    let (a, b) = (length(of: before), length(of: corner))
    var merged = walls[before]
    merged.confirmedLength = nil
    merged.openings += walls[corner].openings.map {
      var opening = $0
      opening.offset += a
      opening.confirmed.remove(.offset)
      return opening
    }
    merged.endHeight = walls[corner].endHeight
    let joint = Vec2(a, max(walls[before].endHeight, walls[corner].startHeight))
    merged.heightBreaks += [joint] + walls[corner].heightBreaks.map { Vec2($0.x + a, $0.y) }
    let top = [Vec2(0, merged.startHeight)] + merged.heightBreaks + [Vec2(a + b, merged.endHeight)]
    let i = walls[before].heightBreaks.count
    if abs((top[i + 2] - top[i]).normalized.cross(joint - top[i])) < 1 {
      merged.heightBreaks.remove(at: i)
    }

    var next = self
    next.walls[before] = merged
    next.corners.remove(at: corner)
    next.walls.remove(at: corner)
    guard Polygon.isSimple(next.corners), Polygon.signedArea(next.corners) * Polygon.signedArea(corners) > 0 else {
      throw .conflict(.wallsCross)
    }
    let index = corner == 0 ? before - 1 : before
    let ratio = next.length(of: index) / (a + b)
    next.walls[index].heightBreaks = merged.heightBreaks.map { Vec2($0.x * ratio, $0.y) }
    next.walls[index].openings = try fitted(merged.openings, ratio: ratio, length: next.length(of: index))
    self = next
  }

  public mutating func put(_ opening: OpeningDraft, on wall: Int) throws(RoomEditError) {
    let length = length(of: wall)
    guard opening.width >= 50, opening.height >= 50 else { throw .tooSmall }
    guard opening.offset >= -Self.tolerance, opening.end <= length + Self.tolerance, opening.sill >= 0,
       opening.sill + opening.height <= height(of: wall, at: opening.offset + opening.width / 2) + Self.tolerance else {
      throw .openingDoesNotFit(opening.id)
    }
    let others = walls[wall].openings.filter { $0.id != opening.id }
    guard !others.contains(where: { $0.offset < opening.end - Self.tolerance && opening.offset < $0.end - Self.tolerance }) else {
      throw .openingsOverlap
    }
    for i in walls.indices { walls[i].openings.removeAll { $0.id == opening.id } }
    walls[wall].openings = (others + [opening]).sorted { $0.offset < $1.offset }
  }

  mutating func lowerOpenings() {
    for i in walls.indices {
      for j in walls[i].openings.indices {
        let opening = walls[i].openings[j]
        let room = height(of: i, at: opening.offset + opening.width / 2) - opening.sill
        if room > 50, opening.height > room { walls[i].openings[j].height = room }
      }
    }
  }

  public mutating func remove(opening: UUID) {
    for i in walls.indices { walls[i].openings.removeAll { $0.id == opening } }
  }

  public func newOpening(_ kind: OpeningKind, on wall: Int) -> OpeningDraft? {
    let length = length(of: wall)
    let ceiling = walls[wall].lowestHeight
    let (width, height, sill): (Double, Double, Double) = switch kind {
    case .door: (900, 2100, 0)
    case .window: (1200, 1200, 900)
    case .passage: (1000, 2100, 0)
    }
    var gaps: [(from: Double, to: Double)] = []
    var from = 0.0
    for opening in walls[wall].openings.sorted(by: { $0.offset < $1.offset }) {
      gaps.append((from, opening.offset))
      from = opening.end
    }
    gaps.append((from, length))
    guard let gap = gaps.max(by: { $0.to - $0.from < $1.to - $1.from }), gap.to - gap.from >= 100 else { return nil }
    let fitted = min(width, gap.to - gap.from)
    let low = min(sill, max(0, ceiling - 300))
    return OpeningDraft(
      kind: kind,
      offset: gap.from + (gap.to - gap.from - fitted) / 2,
      width: fitted,
      height: min(height, ceiling - low),
      sill: low
    )
  }

  public mutating func squareUp(tolerance: Double = .pi / 12) throws(RoomEditError) {
    guard let longest = walls.indices.max(by: { length(of: $0) < length(of: $1) }) else { return }
    let base = direction(of: longest).angle
    let quarter = Double.pi / 2
    let lengths = walls.indices.map { walls[$0].confirmedLength ?? length(of: $0) }
    let angles = walls.indices.map { i in
      let turn = angleDifference(direction(of: i).angle, base)
      let square = (turn / quarter).rounded() * quarter
      return abs(turn - square) <= tolerance ? base + square : base + turn
    }
    let solved: OutlineSolution
    do {
      solved = try OutlineSolver.solve(
        angles: angles, lengths: lengths, confirmed: walls.map(\.confirmedLength), around: corners
      )
    } catch {
      throw .conflict(error)
    }
    try replaceCorners(solved.corners)
  }

  func previous(_ i: Int) -> Int { (i + corners.count - 1) % corners.count }
  func next(_ i: Int) -> Int { (i + 1) % corners.count }
}

extension RoomDraft {
  public static func rectangle(width: Double, depth: Double, height: Double) -> RoomDraft {
    var shape = RoomDraft(corners: [Vec2(0, 0), Vec2(width, 0), Vec2(width, depth), Vec2(0, depth)], height: height)
    shape.walls[0].confirmedLength = width
    shape.walls[1].confirmedLength = depth
    return shape
  }

  public static func lShape(
    width: Double, depth: Double, cutWidth: Double, cutDepth: Double, height: Double
  ) -> RoomDraft? {
    guard cutWidth >= minimumLength, cutDepth >= minimumLength,
       width - cutWidth >= minimumLength, depth - cutDepth >= minimumLength else { return nil }
    var shape = RoomDraft(corners: [
      Vec2(0, 0), Vec2(width - cutWidth, 0), Vec2(width - cutWidth, cutDepth),
      Vec2(width, cutDepth), Vec2(width, depth), Vec2(0, depth),
    ], height: height)
    shape.walls[1].confirmedLength = cutDepth
    shape.walls[2].confirmedLength = cutWidth
    shape.walls[4].confirmedLength = width
    shape.walls[5].confirmedLength = depth
    return shape
  }
}
