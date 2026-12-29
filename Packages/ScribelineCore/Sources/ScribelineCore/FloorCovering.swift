import Foundation
import StructuredQueries

@Table
public struct FloorCovering: Identifiable, Hashable, Codable, Sendable {
  @Column(primaryKey: true)
  public let roomID: Room.ID
  public var name: String
  public var boardLength: Length
  public var boardWidth: Length
  public var boardsPerPack: Int
  public var direction: LayingDirection
  public var wallGap: Length
  public var minimumJointOffset: Length
  public var minimumPieceLength: Length
  public var minimumRowWidth: Length
  public var reservePercent: Int
  public var purchaseID: Purchase.ID?

  public var id: Room.ID { roomID }

  public init(
    roomID: Room.ID,
    name: String = "",
    boardLength: Length,
    boardWidth: Length,
    boardsPerPack: Int,
    direction: LayingDirection = .lengthwise,
    wallGap: Length = .millimeters(10),
    minimumJointOffset: Length = .millimeters(300),
    minimumPieceLength: Length = .millimeters(300),
    minimumRowWidth: Length = .millimeters(50),
    reservePercent: Int = 5,
    purchaseID: Purchase.ID? = nil
  ) {
    self.roomID = roomID
    self.name = name
    self.boardLength = boardLength
    self.boardWidth = boardWidth
    self.boardsPerPack = boardsPerPack
    self.direction = direction
    self.wallGap = wallGap
    self.minimumJointOffset = minimumJointOffset
    self.minimumPieceLength = minimumPieceLength
    self.minimumRowWidth = minimumRowWidth
    self.reservePercent = reservePercent
    self.purchaseID = purchaseID
  }
}

public enum LayingDirection: String, StoredEnum {
  case lengthwise, crosswise, diagonal

  public static let fallback = Self.lengthwise
}
