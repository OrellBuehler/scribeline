import Foundation
import ScribelineCore

enum FloorPlanError: Error, Equatable {
  case invalidOutline
  case tooNarrow
  case invalidCovering
  case tooManyBoards
}

struct FloorPlan: Hashable, Sendable {
  static let maximumBoardCount = 20_000.0
  static let longestRunWithoutExpansionJoint = 8000.0

  let outline: Outline
  let covering: FloorCovering
  let angle: Double
  let laidArea: Double
  let rows: [BoardRow]
  let boardsToLay: Int
  let reserveBoards: Int
  let packs: Int

  init(shape: RoomShape, covering: FloorCovering) throws(FloorPlanError) {
    try self.init(outline: Outline(shape.corners.map(Point.init)), covering: covering)
  }

  var direction: LayingDirection { covering.direction }

  init(outline: Outline, covering: FloorCovering) throws(FloorPlanError) {
    guard covering.isUsable else { throw FloorPlanError.invalidCovering }
    guard outline.area / covering.boardArea <= Self.maximumBoardCount else { throw FloorPlanError.tooManyBoards }
    let angle = outline.longestWallAngle + covering.direction.angleToLongestWall
    let floor = try outline.inset(by: covering.wallGap.millimeters)
    var layout = BoardLayout(covering: covering)
    layout.lay(on: floor.rotated(by: -angle))

    self.outline = outline
    self.covering = covering
    self.angle = angle
    laidArea = floor.area
    rows = layout.rows
    boardsToLay = layout.boardCount
    reserveBoards = (layout.boardCount * covering.reservePercent + 99) / 100
    packs = (boardsToLay + reserveBoards + covering.boardsPerPack - 1) / covering.boardsPerPack
  }

  var floorAreaInSquareMeters: Double { outline.area / 1_000_000 }
  var boardsBought: Int { packs * covering.boardsPerPack }
  var boardsLeftOver: Int { boardsBought - boardsToLay }

  var cuttingWaste: Double {
    max(Double(boardsToLay) * covering.boardArea / laidArea - 1, 0)
  }

  var rowsBreakingRules: [Int] {
    rows.filter { !$0.keepsRules }.map(\.number)
  }

  var mayNeedExpansionJoint: Bool {
    let runs = rows.flatMap(\.runs).map { run in run.reduce(0) { $0 + $1.length } }
    return max(runs.max() ?? 0, rows.reduce(0) { $0 + $1.width }) > Self.longestRunWithoutExpansionJoint
  }

  func corners(of piece: BoardPiece, in row: BoardRow) -> [Point] {
    [
      Point(x: piece.start, y: row.offset),
      Point(x: piece.start + piece.length, y: row.offset),
      Point(x: piece.start + piece.length, y: row.offset + row.width),
      Point(x: piece.start, y: row.offset + row.width),
    ].map { $0.rotated(by: angle) }
  }
}

extension FloorCovering {
  var boardArea: Double { boardLength.millimeters * boardWidth.millimeters }

  var isUsable: Bool {
    boardLength > .zero && boardWidth > .zero && (1...1000).contains(boardsPerPack)
      && [wallGap, minimumJointOffset, minimumPieceLength, minimumRowWidth].allSatisfy { $0 >= .zero }
      && (0...100).contains(reservePercent)
  }
}

extension LayingDirection {
  var angleToLongestWall: Double {
    switch self {
    case .lengthwise: 0
    case .crosswise: 90
    case .diagonal: 45
    }
  }
}
