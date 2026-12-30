import Foundation
import ScribelineCore
import Testing

@testable import FloorPlanner

private let laminate = covering(1285, 192, perPack: 9)

private func covering(
  _ length: Double,
  _ width: Double,
  perPack: Int,
  direction: LayingDirection = .lengthwise,
  wallGap: Double = 10,
  reservePercent: Int = 5
) -> FloorCovering {
  FloorCovering(
    roomID: UUID(),
    boardLength: .millimeters(length),
    boardWidth: .millimeters(width),
    boardsPerPack: perPack,
    direction: direction,
    wallGap: .millimeters(wallGap),
    reservePercent: reservePercent
  )
}

struct FloorPlanTests {
  @Test func rowsOfASimpleRoom() throws {
    let plan = try FloorPlan(outline: .rectangle(length: 5000, width: 4000), covering: laminate)
    #expect(plan.floorAreaInSquareMeters == 20)
    #expect(plan.rows.count == 21)
    #expect(plan.rows.dropLast().allSatisfy { $0.width == 192 && !$0.isRipped })
    #expect(abs(plan.rows[20].width - 140) < 1e-6)
    #expect(plan.rows[20].isRipped)
    #expect(plan.rowsBreakingRules.isEmpty)
  }

  @Test func roomThatNeedsNoCutsHasNoWaste() throws {
    let plan = try FloorPlan(
      outline: .rectangle(length: 2000, width: 1000),
      covering: covering(2000, 200, perPack: 5, wallGap: 0, reservePercent: 0)
    )
    #expect(plan.boardsToLay == 5)
    #expect(plan.packs == 1)
    #expect(plan.boardsLeftOver == 0)
    #expect(plan.cuttingWaste < 1e-9)
    #expect(plan.rows.allSatisfy { $0.runs.count == 1 && $0.runs[0].count == 1 && $0.runs[0][0].isFullLength })
  }

  @Test func offcutStartsTheNextRow() throws {
    let plan = try FloorPlan(
      outline: .rectangle(length: 3000, width: 400),
      covering: covering(2000, 200, perPack: 5, wallGap: 0, reservePercent: 0)
    )
    #expect(plan.rows[0].runs[0].map(\.length) == [2000, 1000])
    #expect(plan.rows[1].runs[0].map(\.offcutFromRow) == [1, nil, nil])
    #expect(plan.rows[1].runs[0][0].board == plan.rows[0].runs[0][1].board)
  }

  @Test func narrowLastRowIsSharedWithTheFirst() throws {
    let plan = try FloorPlan(
      outline: .rectangle(length: 5000, width: 1000 + 20 + 30),
      covering: covering(1200, 200, perPack: 8)
    )
    #expect(plan.rows.count == 6)
    #expect(abs(plan.rows[0].width - 115) < 1e-6)
    #expect(abs(plan.rows[5].width - 115) < 1e-6)
    #expect(plan.rows[1...4].allSatisfy { $0.width == 200 })
  }

  @Test func reserveIsRoundedUpToWholeBoardsAndPacks() throws {
    let outline = try Outline.rectangle(length: 2000, width: 2000)
    func plan(reserve: Int) throws -> FloorPlan {
      try FloorPlan(outline: outline, covering: covering(2000, 200, perPack: 5, wallGap: 0, reservePercent: reserve))
    }
    let without = try plan(reserve: 0)
    let with = try plan(reserve: 5)
    let exact = try plan(reserve: 10)
    #expect((without.boardsToLay, without.reserveBoards, without.packs) == (10, 0, 2))
    #expect((with.boardsToLay, with.reserveBoards, with.packs) == (10, 1, 3))
    #expect((exact.boardsToLay, exact.reserveBoards, exact.packs) == (10, 1, 3))
    #expect(with.boardsLeftOver == 5)
  }

  @Test func directionTurnsTheRows() throws {
    let outline = try Outline.rectangle(length: 5000, width: 3000)
    let lengthwise = try FloorPlan(outline: outline, covering: covering(1285, 192, perPack: 9, direction: .lengthwise))
    let crosswise = try FloorPlan(outline: outline, covering: covering(1285, 192, perPack: 9, direction: .crosswise))
    let diagonal = try FloorPlan(outline: outline, covering: covering(1285, 192, perPack: 9, direction: .diagonal))
    #expect(lengthwise.rows.count == 16)
    #expect(crosswise.rows.count == 26)
    #expect(diagonal.rows.count > lengthwise.rows.count)
    #expect(diagonal.cuttingWaste > lengthwise.cuttingWaste)
  }

  @Test func rulesThatCannotBeKeptAreReported() throws {
    let plan = try FloorPlan(
      outline: .rectangle(length: 3000, width: 1000),
      covering: covering(490, 70, perPack: 20)
    )
    #expect(!plan.rowsBreakingRules.isEmpty)
    try check(plan)
  }

  @Test(arguments: [
    covering(0, 192, perPack: 9),
    covering(1285, -1, perPack: 9),
    covering(1285, 192, perPack: 0),
    covering(1285, 192, perPack: .max),
    covering(1285, 192, perPack: 9, wallGap: -1),
    covering(1285, 192, perPack: 9, reservePercent: -1),
  ])
  func impossibleCoveringsAreRejected(covering: FloorCovering) throws {
    let outline = try Outline.rectangle(length: 5000, width: 4000)
    #expect(throws: FloorPlanError.invalidCovering) { try FloorPlan(outline: outline, covering: covering) }
  }

  @Test func tinyBoardsAreRejectedInsteadOfCountedForever() throws {
    let outline = try Outline.rectangle(length: 5000, width: 4000)
    #expect(throws: FloorPlanError.tooManyBoards) {
      try FloorPlan(outline: outline, covering: covering(1, 1, perPack: 9))
    }
  }

  @Test(.timeLimit(.minutes(1)), arguments: [(1.0, 1000.0), (10_000, 0.1), (50, 20)])
  func extremeBoardsStillFinish(length: Double, width: Double) throws {
    let outline = try Outline.rectangle(length: 5000, width: 4000)
    try check(FloorPlan(outline: outline, covering: covering(length, width, perPack: 9)))
  }

  @Test func narrowRowsAreReportedWhenTheRuleIsTooStrict() throws {
    var boards = covering(1285, 192, perPack: 9)
    boards.minimumRowWidth = .millimeters(100)
    let plan = try FloorPlan(outline: .rectangle(length: 5000, width: 985), covering: boards)
    #expect(plan.rows.first?.width == 98.5)
    #expect(plan.rowsBreakingRules == [1, 6])
  }

  @Test func overhangsBelowAMillimeterNeedNoCut() throws {
    var boards = covering(1285, 192, perPack: 9)
    boards.minimumPieceLength = .zero
    let plan = try FloorPlan(outline: .rectangle(length: 2590.2, width: 980.5), covering: boards)
    #expect(plan.rows.count == 5)
    let lengths = plan.rows.flatMap { $0.runs.joined().map(\.length) }
    #expect(lengths.min()! > 1)
    boards.wallGap = .zero
    let flush = try FloorPlan(outline: .rectangle(length: 2570.2, width: 1000), covering: boards)
    #expect(flush.rows.flatMap { $0.runs.joined().map(\.length) }.min()! > 1)
  }

  @Test func rowAtAStepIsShaped() throws {
    let corners = [(0, 0), (5000, 0), (5000, 985), (3000, 985), (3000, 4000), (0, 4000)]
    let outline = try Outline(corners.map { Point(x: Double($0.0), y: Double($0.1)) })
    let plan = try FloorPlan(outline: outline, covering: laminate)
    #expect(plan.rows.filter(\.isShaped).map(\.number) == [6])
    #expect(CutList(plan).rows[5].isShaped)
    let rectangle = try FloorPlan(outline: .rectangle(length: 5000, width: 4000), covering: laminate)
    #expect(rectangle.rows.filter(\.isShaped).isEmpty)
  }

  @Test func roomShapeIsUsedAsDrawn() throws {
    let shape = RoomShape.rectangle(width: .meters(3), depth: .meters(5), height: .meters(2.4))
    let plan = try FloorPlan(shape: shape, covering: laminate)
    #expect(plan.floorAreaInSquareMeters == 15)
    #expect(plan.rows.count == 16)
    for row in plan.rows {
      for corner in row.runs.joined().flatMap({ plan.corners(of: $0, in: row) }) {
        #expect(corner.x > 9.9 && corner.x < 2990.1 && corner.y > 9.9 && corner.y < 4990.1)
      }
    }
  }

  @Test func cutListNamesEveryCut() throws {
    let plan = try FloorPlan(outline: .rectangle(length: 5000, width: 4000), covering: laminate)
    let list = CutList(plan)
    #expect(list.rows.map(\.number) == Array(1...21))
    #expect(list.rows[0].ripWidth == nil)
    #expect(list.rows[20].ripWidth == .millimeters(140))
    #expect(
      list.rows[0].runs == [
        CutList.Run(first: nil, fullBoards: 3, last: .init(length: .millimeters(1125), offcutFromRow: nil))
      ])
    for (row, listed) in zip(plan.rows, list.rows) {
      let cuts = listed.runs.flatMap { [$0.first, $0.last] }.compactMap { $0 }
      let full = listed.runs.reduce(0) { $0 + $1.fullBoards }
      #expect(cuts.count + full == row.runs.joined().count)
    }
  }

  @Test(arguments: LayingDirection.allCases, 0..<40)
  func randomRoomsAreCoveredByRealBoards(direction: LayingDirection, seed: UInt64) throws {
    var random = SeededGenerator(state: seed &* 7919 &+ 17)
    func value(_ range: ClosedRange<Double>) -> Double {
      (Double.random(in: range, using: &random) * 10).rounded() / 10
    }
    let length = value(1500...9000)
    let width = value(1500...7000)
    let cutLength = value(200...(length - 500))
    let cutWidth = value(200...(width - 500))
    let shapes: [[(Double, Double)]] = [
      [(0, 0), (length, 0), (length, width), (0, width)],
      [
        (0, 0), (length, 0), (length, width - cutWidth), (length - cutLength, width - cutWidth),
        (length - cutLength, width), (0, width),
      ],
      [
        (0, 0), (length, 0), (length, width), (length - 200, width), (length - 200, cutWidth), (200, cutWidth),
        (200, width), (0, width),
      ],
      [(0, 0), (length, value(0...300)), (length - value(0...400), width), (value(0...300), width - value(0...300))],
    ]
    let shape = shapes[Int(seed) % shapes.count]
    let turned = value(0...360)
    let outline = try Outline(shape.map { Point(x: $0.0, y: $0.1).rotated(by: turned) })
    let perPack = Int.random(in: 5...10, using: &random)
    let boards = covering(value(900...2200), value(120...240), perPack: perPack, direction: direction)
    let plan = try FloorPlan(outline: outline, covering: boards)
    try check(plan)
    #expect(plan.rowsBreakingRules.count <= plan.rows.count / 4)

    let floor = try outline.inset(by: plan.covering.wallGap.millimeters).rotated(by: -plan.angle)
    let xs = floor.points.map(\.x)
    for _ in 0..<200 {
      let point = Point(
        x: .random(in: xs.min()!...xs.max()!, using: &random), y: .random(in: floor.yRange, using: &random))
      guard contains(floor, point) else { continue }
      let isCovered = plan.rows.contains { row in
        covers(row.offset, row.width, point.y)
          && row.runs.joined().contains { covers($0.start, $0.length, point.x) }
      }
      #expect(isCovered)
    }
  }

  private func check(_ plan: FloorPlan) throws {
    let pieces = plan.rows.flatMap { $0.runs.joined() }
    #expect(Set(pieces.map(\.board)) == Set(1...plan.boardsToLay))
    for (_, cuts) in Dictionary(grouping: pieces, by: \.board) {
      let sawn = Double(cuts.count - 1) * BoardLayout.sawKerf
      #expect(cuts.map(\.length).reduce(sawn, +) <= plan.covering.boardLength.millimeters + 1e-6)
    }
    #expect(plan.cuttingWaste >= -1e-6)
    #expect(plan.boardsBought >= plan.boardsToLay + plan.reserveBoards)
    #expect(plan.boardsBought - plan.covering.boardsPerPack < plan.boardsToLay + plan.reserveBoards)

    var above: [Double] = []
    for row in plan.rows {
      var joints: [Double] = []
      for run in row.runs {
        for (piece, next) in zip(run, run.dropFirst()) {
          #expect(abs(piece.start + piece.length - next.start) < 1e-6)
          joints.append(next.start)
        }
        if row.keepsRules, run.count > 1 {
          #expect(run.allSatisfy { $0.length >= plan.covering.minimumPieceLength.millimeters - 1e-5 })
        }
      }
      if row.keepsRules {
        for joint in joints {
          #expect(above.allSatisfy { abs($0 - joint) >= plan.covering.minimumJointOffset.millimeters - 1e-5 })
        }
      }
      above = joints
    }
  }

  private func covers(_ start: Double, _ length: Double, _ value: Double) -> Bool {
    value >= start - 1e-6 && value <= start + length + 1 + 1e-6
  }

  private func contains(_ outline: Outline, _ point: Point) -> Bool {
    var inside = false
    let points = outline.points
    for i in points.indices {
      let a = points[i]
      let b = points[(i + 1) % points.count]
      if (a.y > point.y) != (b.y > point.y), point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x {
        inside.toggle()
      }
    }
    return inside
  }
}

private struct SeededGenerator: RandomNumberGenerator {
  var state: UInt64

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}
