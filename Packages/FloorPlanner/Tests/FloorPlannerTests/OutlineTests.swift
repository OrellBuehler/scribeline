import Testing

@testable import FloorPlanner

private func outline(_ points: [(Double, Double)]) throws -> Outline {
  try Outline(points.map { Point(x: $0.0, y: $0.1) })
}

extension Outline {
  static func rectangle(length: Double, width: Double) throws -> Outline {
    try Outline([
      Point(x: 0, y: 0), Point(x: length, y: 0), Point(x: length, y: width), Point(x: 0, y: width),
    ])
  }
}

private func isClose(_ a: Double, _ b: Double, within limit: Double = 1e-6) -> Bool {
  abs(a - b) <= limit
}

struct OutlineTests {
  let lShape = [(0.0, 0.0), (5000, 0), (5000, 2000), (3000, 2000), (3000, 4000), (0, 4000)]

  @Test func areaOfRectangle() throws {
    #expect(try Outline.rectangle(length: 5000, width: 4000).area == 20_000_000)
  }

  @Test func areaDoesNotDependOnDrawingDirection() throws {
    #expect(try outline(lShape).area == 16_000_000)
    #expect(try outline(lShape.reversed()).area == 16_000_000)
  }

  @Test func redundantPointsAreDropped() throws {
    let room = try outline([(0, 0), (0, 0), (2500, 0), (5000, 0), (5000, 4000), (0, 4000), (0, 0)])
    #expect(room.points.count == 4)
    #expect(room.area == 20_000_000)
  }

  @Test(arguments: [
    [(0.0, 0.0), (1000, 0)],
    [(0, 0), (1000, 0), (2000, 0)],
    [(0, 0), (1000, 1000), (1000, 0), (0, 1000)],
    [(0, 0), (4000, 0), (4000, 3000), (2000, 0), (0, 3000)],
    [(0, 0), (4000, 0), (4000, 3000), (.nan, 3000)],
    [(0, 0), (4000, 0), (4000, .infinity), (0, 3000)],
  ])
  func brokenOutlinesAreRejected(points: [(Double, Double)]) {
    #expect(throws: FloorPlanError.invalidOutline) { try outline(points) }
  }

  @Test func longestWallAngle() throws {
    #expect(try Outline.rectangle(length: 5000, width: 4000).longestWallAngle == 0)
    #expect(isClose(try Outline.rectangle(length: 3000, width: 4000).longestWallAngle, 90))
    let tilted = try Outline.rectangle(length: 5000, width: 4000).rotated(by: 200)
    #expect(isClose(tilted.longestWallAngle, 20))
  }

  @Test func insetRectangle() throws {
    let inset = try Outline.rectangle(length: 5000, width: 4000).inset(by: 10)
    #expect(isClose(inset.area, 4980 * 3980))
  }

  @Test func insetFollowsInnerCorners() throws {
    let inset = try outline(lShape).inset(by: 10)
    #expect(isClose(inset.area, 4980 * 1980 + 2980 * 2000))
  }

  @Test func insetRemovesTinyChamfer() throws {
    let inset = try outline([(0, 0), (4998, 0), (5000, 2), (5000, 4000), (0, 4000)]).inset(by: 10)
    #expect(isClose(inset.area, 4980 * 3980, within: 10))
  }

  @Test func insetClosesNicheNarrowerThanBothGaps() throws {
    let room = try outline([
      (0, 0), (5000, 0), (5000, 4000), (2015, 4000), (2015, 4300), (2000, 4300), (2000, 4000), (0, 4000),
    ])
    #expect(isClose(try room.inset(by: 10).area, 4980 * 3980))
  }

  @Test func roomNarrowerThanTheGapsIsRejected() throws {
    let room = try Outline.rectangle(length: 5000, width: 15)
    #expect(throws: FloorPlanError.tooNarrow) { try room.inset(by: 10) }
  }

  @Test func roomWithANeckNarrowerThanTheGapsIsRejected() throws {
    let room = try outline([
      (0, 0), (2000, 0), (2000, 990), (2500, 990), (2500, 0), (4500, 0),
      (4500, 2000), (2500, 2000), (2500, 1005), (2000, 1005), (2000, 2000), (0, 2000),
    ])
    #expect(throws: FloorPlanError.tooNarrow) { try room.inset(by: 10) }
    #expect(try room.inset(by: 5).area > 0)
  }

  @Test func spansCoverTheLongestPartOfTheStrip() throws {
    let room = try outline(lShape)
    #expect(room.spans(from: 0, to: 200).map(\.range) == [0...5000])
    #expect(room.spans(from: 1900, to: 2100).map(\.range) == [0...5000])
    #expect(room.spans(from: 2000, to: 2200).map(\.range) == [0...3000])
  }

  @Test func spansSplitAroundAWall() throws {
    let uShape = try outline([
      (0, 0), (5000, 0), (5000, 3000), (3000, 3000), (3000, 1000), (2000, 1000), (2000, 3000), (0, 3000),
    ])
    #expect(uShape.spans(from: 0, to: 200).map(\.range) == [0...5000])
    #expect(uShape.spans(from: 900, to: 1100).map(\.range) == [0...5000])
    #expect(uShape.spans(from: 1000, to: 1200).map(\.range) == [0...2000, 3000...5000])
    let upsideDown = uShape.rotated(by: 180)
    #expect(upsideDown.spans(from: -1100, to: -900).count == 1)
    #expect(upsideDown.spans(from: -1200, to: -1000).count == 2)
  }

  @Test func spansReachTheTipOfASlantedWall() throws {
    let room = try outline([(0, 0), (4000, 0), (5000, 1000), (0, 1000)])
    let spans = room.spans(from: 0, to: 200)
    #expect(spans.count == 1)
    #expect(isClose(spans[0].range.upperBound, 4200))
  }
}
