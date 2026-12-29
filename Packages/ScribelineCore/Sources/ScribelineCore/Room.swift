import Foundation
import StructuredQueries

@Table
public struct Room: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var projectID: Project.ID
  public var name: String
  public var position: Int
  @Column(as: RoomShape?.JSONRepresentation.self)
  public var shape: RoomShape?
  public var scanFileID: StoredFile.ID?
  public var scanModelFileID: StoredFile.ID?
  public var scannedAt: Date?

  public init(
    id: UUID = UUID(),
    projectID: Project.ID,
    name: String,
    position: Int = 0,
    shape: RoomShape? = nil,
    scanFileID: StoredFile.ID? = nil,
    scanModelFileID: StoredFile.ID? = nil,
    scannedAt: Date? = nil
  ) {
    self.id = id
    self.projectID = projectID
    self.name = name
    self.position = position
    self.shape = shape
    self.scanFileID = scanFileID
    self.scanModelFileID = scanModelFileID
    self.scannedAt = scannedAt
  }
}
