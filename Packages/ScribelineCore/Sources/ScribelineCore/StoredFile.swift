import Foundation
import StructuredQueries

@Table
public struct StoredFile: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var projectID: Project.ID
  public var name: String
  public var byteCount: Int
  public var addedAt: Date

  public init(
    id: UUID = UUID(),
    projectID: Project.ID,
    name: String,
    byteCount: Int,
    addedAt: Date = Date()
  ) {
    self.id = id
    self.projectID = projectID
    self.name = name
    self.byteCount = byteCount
    self.addedAt = addedAt
  }
}

@Table
public struct Photo: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var projectID: Project.ID
  public var roomID: Room.ID?
  public var stepID: Step.ID?
  public var fileID: StoredFile.ID
  public var depthFileID: StoredFile.ID?
  public var caption: String
  public var position: Int
  public var takenAt: Date
  public var showsResult: Bool

  public init(
    id: UUID = UUID(),
    projectID: Project.ID,
    roomID: Room.ID? = nil,
    stepID: Step.ID? = nil,
    fileID: StoredFile.ID,
    depthFileID: StoredFile.ID? = nil,
    caption: String = "",
    position: Int = 0,
    takenAt: Date = Date(),
    showsResult: Bool = false
  ) {
    self.id = id
    self.projectID = projectID
    self.roomID = roomID
    self.stepID = stepID
    self.fileID = fileID
    self.depthFileID = depthFileID
    self.caption = caption
    self.position = position
    self.takenAt = takenAt
    self.showsResult = showsResult
  }
}
