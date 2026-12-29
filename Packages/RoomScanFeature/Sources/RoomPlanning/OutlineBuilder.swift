import Foundation

struct OutlineEdge: Equatable {
  var wall: UUID?
  var start: Vec2
}

struct ScannedSegment {
  var id: UUID
  var a: Vec2
  var b: Vec2

  func end(_ i: Int) -> Vec2 { i == 0 ? a : b }
  var direction: Vec2 { (b - a).normalized }
  var length: Double { a.distance(to: b) }
}

struct OutlineBuilder {
  var segments: [ScannedSegment]
  var cornerTolerance = 150.0

  private typealias HalfEdge = (from: Int, to: Int, segment: Int?)

  func outline(bridgingGaps: Bool) -> [OutlineEdge]? {
    var node = clusterEnds()
    var bridges: [(Int, Int)] = []
    if bridgingGaps { bridges = bridge(&node) }

    var edges = segments.indices.map { (node[2 * $0], node[2 * $0 + 1], Optional($0)) }
    edges += bridges.map { ($0.0, $0.1, nil) }
    edges = prune(edges)
    guard edges.count > 2 else { return nil }

    var ends: [Int: [Vec2]] = [:]
    for i in node.indices { ends[node[i], default: []].append(segments[i / 2].end(i % 2)) }
    let position = ends.mapValues { $0.reduce(.zero, +) / Double($0.count) }

    guard let loop = largestLoop(edges, position), loop.count > 2 else { return nil }
    return refine(loop, position, node)
  }

  private func clusterEnds() -> [Int] {
    let count = segments.count * 2
    var node = Array(0..<count)
    var pairs: [(Double, Int, Int)] = []
    for i in 0..<count {
      for j in (i + 1)..<max(count, i + 1) where i / 2 != j / 2 {
        let d = segments[i / 2].end(i % 2).distance(to: segments[j / 2].end(j % 2))
        if d <= cornerTolerance { pairs.append((d, i, j)) }
      }
    }
    for (_, i, j) in pairs.sorted(by: { $0.0 < $1.0 }) where node[i] != node[j] {
      let merged = node.indices.filter { node[$0] == node[i] || node[$0] == node[j] }
      if Set(merged.map { $0 / 2 }).count == merged.count {
        let target = node[i]
        for k in merged { node[k] = target }
      }
    }
    return node
  }

  private func bridge(_ node: inout [Int]) -> [(Int, Int)] {
    var loose = node.indices.filter { i in node.filter { $0 == node[i] }.count == 1 }
    var bridges: [(Int, Int)] = []
    while loose.count > 1 {
      var best: (Double, Int, Int)?
      for (k, i) in loose.enumerated() {
        for j in loose[(k + 1)...] where i / 2 != j / 2 {
          let d = segments[i / 2].end(i % 2).distance(to: segments[j / 2].end(j % 2))
          if d < best?.0 ?? .infinity { best = (d, i, j) }
        }
      }
      guard let (gap, i, j) = best else { break }
      loose.removeAll { $0 == i || $0 == j }
      if meets(i, j, within: gap) {
        node[j] = node[i]
      } else {
        bridges.append((node[i], node[j]))
      }
    }
    return bridges
  }

  private func meets(_ i: Int, _ j: Int, within gap: Double) -> Bool {
    let (s, t) = (segments[i / 2], segments[j / 2])
    let (p, q) = (s.end(i % 2), t.end(j % 2))
    let outS = i % 2 == 0 ? s.direction * -1 : s.direction
    let outT = j % 2 == 0 ? t.direction * -1 : t.direction
    guard abs(outS.cross(outT)) > sin(.pi / 6),
       let x = Polygon.intersection(p, outS, q, outT) else { return false }
    return (x - p).dot(outS) > -cornerTolerance && (x - q).dot(outT) > -cornerTolerance
      && x.distance(to: p) <= min(gap, 1500) + 1 && x.distance(to: q) <= min(gap, 1500) + 1
  }

  private func prune(_ edges: [(Int, Int, Int?)]) -> [(Int, Int, Int?)] {
    var edges = edges
    while true {
      var degree: [Int: Int] = [:]
      for e in edges {
        degree[e.0, default: 0] += 1
        degree[e.1, default: 0] += 1
      }
      let kept = edges.filter { degree[$0.0]! > 1 && degree[$0.1]! > 1 && $0.0 != $0.1 }
      if kept.count == edges.count { return kept }
      edges = kept
    }
  }

  private func largestLoop(_ edges: [(Int, Int, Int?)], _ position: [Int: Vec2]) -> [HalfEdge]? {
    let half: [HalfEdge] = edges.flatMap { [($0.0, $0.1, $0.2), ($0.1, $0.0, $0.2)] }
    var outgoing: [Int: [Int]] = [:]
    for (i, h) in half.enumerated() { outgoing[h.from, default: []].append(i) }
    for key in outgoing.keys {
      outgoing[key]!.sort {
        (position[half[$0].to]! - position[key]!).angle < (position[half[$1].to]! - position[key]!).angle
      }
    }
    var visited = Set<Int>()
    var best: (Double, [HalfEdge])?
    for first in half.indices where !visited.contains(first) {
      var loop: [HalfEdge] = []
      var current = first
      while visited.insert(current).inserted {
        loop.append(half[current])
        let around = outgoing[half[current].to]!
        let back = around.firstIndex(of: current ^ 1)!
        current = around[(back + 1) % around.count]
      }
      let area = Polygon.signedArea(loop.map { position[$0.from]! })
      if abs(area) > best.map({ abs($0.0) }) ?? 0 { best = (area, loop) }
    }
    guard let (area, loop) = best else { return nil }
    return area > 0 ? loop : loop.reversed().map { ($0.to, $0.from, $0.segment) }
  }

  private func refine(_ loop: [HalfEdge], _ position: [Int: Vec2], _ node: [Int]) -> [OutlineEdge] {
    loop.indices.map { i in
      let previous = loop[(i + loop.count - 1) % loop.count]
      let current = loop[i]
      let fallback = position[current.from]!
      guard let s = previous.segment, let t = current.segment else {
        let own = [previous.segment, current.segment].compactMap { $0 }.first
        let corner = own.map { k in segments[k].end(node[2 * k] == current.from ? 0 : 1) }
        return OutlineEdge(wall: current.segment.map { segments[$0].id }, start: corner ?? fallback)
      }
      let (u, v) = (segments[s].direction, segments[t].direction)
      let p = segments[s].end(node[2 * s] == current.from ? 0 : 1)
      let q = segments[t].end(node[2 * t] == current.from ? 0 : 1)
      var corner = (p + q) / 2
      if abs(u.cross(v)) > sin(.pi / 18), let x = Polygon.intersection(p, u, q, v),
       max(x.distance(to: p), x.distance(to: q)) <= max(2 * cornerTolerance, 1.5 * p.distance(to: q)) {
        corner = x
      }
      return OutlineEdge(wall: segments[t].id, start: corner)
    }
  }
}
