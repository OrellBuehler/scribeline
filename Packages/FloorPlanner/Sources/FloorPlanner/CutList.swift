import Foundation
import ScribelineCore

struct CutList: Hashable, Sendable {
  struct Cut: Hashable, Sendable {
    let length: Length
    let offcutFromRow: Int?
  }

  struct Run: Hashable, Sendable {
    let first: Cut?
    let fullBoards: Int
    let last: Cut?
  }

  struct Row: Identifiable, Hashable, Sendable {
    let number: Int
    let ripWidth: Length?
    let isShaped: Bool
    let runs: [Run]

    var id: Int { number }
  }

  let rows: [Row]

  init(_ plan: FloorPlan) {
    rows = plan.rows.map { row in
      Row(
        number: row.number,
        ripWidth: row.isRipped ? Self.sawn(row.width) : nil,
        isShaped: row.isShaped,
        runs: row.runs.map { pieces in
          let first = pieces.first.flatMap(Self.cut)
          let last = pieces.count > 1 ? pieces.last.flatMap(Self.cut) : nil
          return Run(first: first, fullBoards: pieces.count { $0.isFullLength }, last: last)
        }
      )
    }
  }

  private static func cut(_ piece: BoardPiece) -> Cut? {
    piece.isFullLength ? nil : Cut(length: sawn(piece.length), offcutFromRow: piece.offcutFromRow)
  }

  private static func sawn(_ millimeters: Double) -> Length {
    .millimeters(millimeters.rounded())
  }
}
