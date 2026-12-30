import Foundation
import ScribelineCore

struct BoardPiece: Hashable, Sendable {
  let board: Int
  let start: Double
  let length: Double
  let isFullLength: Bool
  let offcutFromRow: Int?
}

struct BoardRow: Hashable, Sendable {
  let number: Int
  let offset: Double
  let width: Double
  let isRipped: Bool
  let runs: [[BoardPiece]]
  let isShaped: Bool
  let keepsRules: Bool
}

struct BoardLayout {
  private struct Offcut {
    let board: Int
    let row: Int
    let length: Double
  }

  private struct Limits {
    var jointOffset: Double
    var pieceLength: Double
  }

  private struct Choice {
    var start: Double
    var startOffcut: Int?
    var end: Double
    var fullBoards: Int
    var newBoards: Int
    var scrap: Double
  }

  static let sawKerf = 3.0
  static let smallestShapedOffset = 20.0

  let boardLength: Double
  let boardWidth: Double
  let minimumRowWidth: Double
  let slack: Double
  private let strict: Limits
  private(set) var rows: [BoardRow] = []
  private(set) var boardCount = 0
  private var startOffcuts: [Offcut] = []
  private var endOffcuts: [Offcut] = []

  init(covering: FloorCovering) {
    boardLength = covering.boardLength.millimeters
    boardWidth = covering.boardWidth.millimeters
    minimumRowWidth = covering.minimumRowWidth.millimeters
    slack = min(1, boardLength / 2, boardWidth / 2)
    strict = Limits(
      jointOffset: covering.minimumJointOffset.millimeters,
      pieceLength: covering.minimumPieceLength.millimeters
    )
  }

  mutating func lay(on floor: Outline) {
    let extent = floor.yRange
    var bottom = extent.lowerBound
    let strips = rowWidths(for: extent.upperBound - extent.lowerBound).map { width in
      defer { bottom += width }
      let spans = floor.spans(from: bottom, to: bottom + width).filter { $0.length > slack }
      return (offset: bottom, width: width, spans: spans)
    }
    var previousJoints: [Double] = []
    for (index, strip) in strips.enumerated() {
      let following = index + 1 < strips.count ? strips[index + 1].spans : []
      var joints: [Double] = []
      var runs: [[BoardPiece]] = []
      var keepsRules = strips.count == 1 || strip.width >= min(minimumRowWidth, boardWidth) - tolerance
      for span in strip.spans {
        let run = fill(span, row: index + 1, avoiding: previousJoints, laid: joints, following: following)
        runs.append(run.pieces)
        joints += run.pieces.dropFirst().map(\.start)
        keepsRules = keepsRules && run.keepsRules
      }
      rows.append(
        BoardRow(
          number: index + 1,
          offset: strip.offset,
          width: strip.width,
          isRipped: strip.width < boardWidth - tolerance,
          runs: runs,
          isShaped: strip.spans.contains {
            $0.length * strip.width - $0.area > Self.smallestShapedOffset * strip.width
          },
          keepsRules: keepsRules
        ))
      previousJoints = joints
    }
  }

  private func rowWidths(for total: Double) -> [Double] {
    let count = max(Int(((total - slack) / boardWidth).rounded(.up)), 1)
    var widths = Array(repeating: boardWidth, count: count)
    let last = min(total - Double(count - 1) * boardWidth, boardWidth)
    widths[count - 1] = last
    if count > 1, last < minimumRowWidth - tolerance {
      widths[0] = (boardWidth + last) / 2
      widths[count - 1] = widths[0]
    }
    return widths
  }

  private mutating func fill(
    _ span: Outline.Span,
    row: Int,
    avoiding joints: [Double],
    laid: [Double],
    following: [Outline.Span]
  ) -> (pieces: [BoardPiece], keepsRules: Bool) {
    let length = span.length
    if length <= boardLength + slack {
      return ([singlePiece(min(length, boardLength), at: span.range.lowerBound, row: row)], true)
    }
    let attempts = [
      strict, Limits(jointOffset: 0, pieceLength: strict.pieceLength), Limits(jointOffset: 0, pieceLength: 0),
    ]
    for (index, limits) in attempts.enumerated() {
      let choices = choices(for: span, avoiding: joints, limits: limits)
      guard let cheapest = choices.first else { continue }
      let farSighted = choices.first { choice in
        let next = laid + self.joints(in: span, start: choice.start)
        return following.allSatisfy { hasStart(for: $0, avoiding: next, limits: strict) }
      }
      return (place(farSighted ?? cheapest, at: span.range.lowerBound, row: row), index == 0)
    }
    preconditionFailure("A row can always start with a full board")
  }

  private func joints(in span: Outline.Span, start: Double) -> [Double] {
    let (full, end) = split(span.length - start)
    return (0..<(end == 0 ? full : full + 1)).map { span.range.lowerBound + start + Double($0) * boardLength }
  }

  private func hasStart(for span: Outline.Span, avoiding joints: [Double], limits: Limits) -> Bool {
    span.length <= boardLength + slack
      || candidateStarts(for: span, avoiding: joints, limits: limits)
        .contains { isAllowed($0, in: span, avoiding: joints, limits: limits) }
  }

  private func candidateStarts(for span: Outline.Span, avoiding joints: [Double], limits: Limits) -> Set<Double> {
    func wrapped(_ value: Double) -> Double {
      let rest = value.truncatingRemainder(dividingBy: boardLength)
      let positive = rest < 0 ? rest + boardLength : rest
      let rounded = (positive * 1e7).rounded() / 1e7
      return rounded < tolerance ? boardLength : rounded
    }

    let length = span.length
    var starts: Set = [boardLength, wrapped(length), wrapped(length - limits.pieceLength)]
    if limits.jointOffset > 0 {
      for joint in joints {
        starts.insert(wrapped(joint + limits.jointOffset - span.range.lowerBound))
        starts.insert(wrapped(joint - limits.jointOffset - span.range.lowerBound))
      }
    }
    return starts
  }

  private func isAllowed(
    _ start: Double, in span: Outline.Span, avoiding joints: [Double], limits: Limits
  ) -> Bool {
    guard start > slack, start >= limits.pieceLength - tolerance, start <= boardLength + tolerance else {
      return false
    }
    let (full, end) = split(span.length - start)
    guard end == 0 || end >= limits.pieceLength - tolerance else { return false }
    guard limits.jointOffset > 0 else { return true }
    let last = Double(end == 0 ? full - 1 : full)
    return joints.allSatisfy { joint in
      let distance = joint - span.range.lowerBound - start
      let nearest = min(max((distance / boardLength).rounded(), 0), last)
      return abs(distance - nearest * boardLength) >= limits.jointOffset - tolerance
    }
  }

  private func choices(for span: Outline.Span, avoiding joints: [Double], limits: Limits) -> [Choice] {
    let length = span.length
    let starts = candidateStarts(for: span, avoiding: joints, limits: limits)
      .filter { isAllowed($0, in: span, avoiding: joints, limits: limits) }
      .sorted(by: >)

    func choice(_ start: Double, offcut: Int?) -> Choice {
      let (full, end) = split(length - start)
      let startScrap = (offcut.map { startOffcuts[$0].length } ?? boardLength) - start
      var endSource: Double?
      if end > 0 {
        let rest = offcut == nil ? boardLength - start - Self.sawKerf : 0
        endSource = (endOffcuts.map(\.length) + [rest]).filter { $0 >= end - tolerance }.min()
      }
      let endScrap = endSource.map { $0 - end } ?? 0
      return Choice(
        start: start,
        startOffcut: offcut,
        end: end,
        fullBoards: full,
        newBoards: full + (offcut == nil ? 1 : 0) + (end > 0 && endSource == nil ? 1 : 0),
        scrap: ((startScrap + endScrap) * 10).rounded() / 10
      )
    }

    var choices: [Choice] = []
    for index in startOffcuts.indices.reversed() {
      let available = startOffcuts[index].length
      if isAllowed(available, in: span, avoiding: joints, limits: limits) {
        choices.append(choice(available, offcut: index))
      }
      choices += starts.filter { $0 < available }.map { choice($0, offcut: index) }
    }
    choices += starts.map { choice($0, offcut: nil) }
    return choices.enumerated()
      .sorted {
        ($0.element.newBoards, $0.element.scrap, $0.offset) < ($1.element.newBoards, $1.element.scrap, $1.offset)
      }
      .map(\.element)
  }

  private func split(_ length: Double) -> (full: Int, end: Double) {
    let full = max(Int(((length + tolerance) / boardLength).rounded(.down)), 0)
    let end = length - Double(full) * boardLength
    return (full, end <= slack ? 0 : end)
  }

  private func smallest(in offcuts: [Offcut], atLeast length: Double) -> Int? {
    offcuts.indices
      .filter { offcuts[$0].length >= length - tolerance }
      .min { offcuts[$0].length < offcuts[$1].length }
  }

  private mutating func newBoard() -> Int {
    boardCount += 1
    return boardCount
  }

  private mutating func place(_ choice: Choice, at origin: Double, row: Int) -> [BoardPiece] {
    var pieces: [BoardPiece] = []
    var x = origin

    func isFull(_ length: Double) -> Bool { length >= boardLength - tolerance }

    if let index = choice.startOffcut {
      let offcut = startOffcuts.remove(at: index)
      pieces.append(
        BoardPiece(
          board: offcut.board, start: x, length: choice.start, isFullLength: false, offcutFromRow: offcut.row
        ))
    } else {
      let number = newBoard()
      pieces.append(
        BoardPiece(
          board: number, start: x, length: choice.start, isFullLength: isFull(choice.start), offcutFromRow: nil
        ))
      keep(boardLength - choice.start, of: number, row: row, in: \.endOffcuts)
    }
    x += choice.start

    for _ in 0..<choice.fullBoards {
      pieces.append(
        BoardPiece(
          board: newBoard(), start: x, length: boardLength, isFullLength: true, offcutFromRow: nil
        ))
      x += boardLength
    }

    guard choice.end > 0 else { return pieces }
    if let index = smallest(in: endOffcuts, atLeast: choice.end) {
      let offcut = endOffcuts.remove(at: index)
      pieces.append(
        BoardPiece(
          board: offcut.board, start: x, length: choice.end, isFullLength: false, offcutFromRow: offcut.row
        ))
    } else {
      let number = newBoard()
      pieces.append(
        BoardPiece(
          board: number, start: x, length: choice.end, isFullLength: isFull(choice.end), offcutFromRow: nil
        ))
      keep(boardLength - choice.end, of: number, row: row, in: \.startOffcuts)
    }
    return pieces
  }

  private mutating func singlePiece(_ length: Double, at x: Double, row: Int) -> BoardPiece {
    let fromStart = smallest(in: startOffcuts, atLeast: length)
    let fromEnd = smallest(in: endOffcuts, atLeast: length)
    let useEnd =
      switch (fromStart, fromEnd) {
      case (let start?, let end?): endOffcuts[end].length <= startOffcuts[start].length
      case (nil, _?): true
      default: false
      }
    if useEnd || fromStart != nil {
      let offcut = useEnd ? endOffcuts.remove(at: fromEnd!) : startOffcuts.remove(at: fromStart!)
      return BoardPiece(
        board: offcut.board, start: x, length: length, isFullLength: false, offcutFromRow: offcut.row
      )
    }
    let number = newBoard()
    keep(boardLength - length, of: number, row: row, in: \.startOffcuts)
    return BoardPiece(
      board: number, start: x, length: length,
      isFullLength: length >= boardLength - tolerance, offcutFromRow: nil
    )
  }

  private mutating func keep(
    _ remainder: Double, of board: Int, row: Int, in pool: WritableKeyPath<BoardLayout, [Offcut]>
  ) {
    let usable = remainder - Self.sawKerf
    if usable > tolerance { self[keyPath: pool].append(Offcut(board: board, row: row, length: usable)) }
  }
}
