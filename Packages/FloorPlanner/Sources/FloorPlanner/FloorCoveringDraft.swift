import Foundation
import ScribelineCore

struct FloorCoveringDraft: Hashable, Sendable {
  var name = ""
  var boardLength = ""
  var boardWidth = ""
  var boardsPerPack = ""
  var direction = LayingDirection.lengthwise
  var wallGap = "10"
  var minimumJointOffset = "300"
  var minimumPieceLength = "300"
  var minimumRowWidth = "50"
  var reservePercent = 5

  init() {}

  init(_ covering: FloorCovering, locale: Locale = .autoupdatingCurrent) {
    func text(_ length: Length) -> String {
      length.millimeters.formatted(.number.grouping(.never).precision(.fractionLength(0...1)).locale(locale))
    }
    name = covering.name
    boardLength = text(covering.boardLength)
    boardWidth = text(covering.boardWidth)
    boardsPerPack = String(covering.boardsPerPack)
    direction = covering.direction
    wallGap = text(covering.wallGap)
    minimumJointOffset = text(covering.minimumJointOffset)
    minimumPieceLength = text(covering.minimumPieceLength)
    minimumRowWidth = text(covering.minimumRowWidth)
    reservePercent = covering.reservePercent
  }

  func covering(for roomID: Room.ID, purchaseID: Purchase.ID? = nil) -> FloorCovering? {
    func length(_ text: String) -> Length? { Length(parsing: text, defaultUnit: .millimeters) }
    guard
      let boardLength = length(boardLength),
      let boardWidth = length(boardWidth),
      let boardsPerPack = Int(boardsPerPack.trimmingCharacters(in: .whitespaces)),
      let wallGap = length(wallGap),
      let minimumJointOffset = length(minimumJointOffset),
      let minimumPieceLength = length(minimumPieceLength),
      let minimumRowWidth = length(minimumRowWidth)
    else { return nil }
    let covering = FloorCovering(
      roomID: roomID,
      name: name.trimmingCharacters(in: .whitespacesAndNewlines),
      boardLength: boardLength,
      boardWidth: boardWidth,
      boardsPerPack: boardsPerPack,
      direction: direction,
      wallGap: wallGap,
      minimumJointOffset: minimumJointOffset,
      minimumPieceLength: minimumPieceLength,
      minimumRowWidth: minimumRowWidth,
      reservePercent: reservePercent,
      purchaseID: purchaseID
    )
    return covering.isUsable ? covering : nil
  }
}
