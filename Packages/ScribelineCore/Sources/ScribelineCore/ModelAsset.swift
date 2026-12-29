import Foundation
import StructuredQueries

@Table
public struct ModelAsset: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var projectID: Project.ID
  public var roomID: Room.ID?
  public var name: String
  public var usdzFileID: StoredFile.ID?
  @Column(as: [StoredFile.ID].JSONRepresentation.self)
  public var originalFileIDs: [StoredFile.ID]
  public var width: Length
  public var height: Length
  public var depth: Length
  public var sourceUnit: ModelUnit
  public var upAxis: UpAxis
  public var addedAt: Date

  public init(
    id: UUID = UUID(),
    projectID: Project.ID,
    roomID: Room.ID? = nil,
    name: String,
    usdzFileID: StoredFile.ID? = nil,
    originalFileIDs: [StoredFile.ID],
    width: Length,
    height: Length,
    depth: Length,
    sourceUnit: ModelUnit = .meters,
    upAxis: UpAxis = .y,
    addedAt: Date = Date()
  ) {
    self.id = id
    self.projectID = projectID
    self.roomID = roomID
    self.name = name
    self.usdzFileID = usdzFileID
    self.originalFileIDs = originalFileIDs
    self.width = width
    self.height = height
    self.depth = depth
    self.sourceUnit = sourceUnit
    self.upAxis = upAxis
    self.addedAt = addedAt
  }
}

public enum ModelUnit: String, StoredEnum {
  case millimeters, centimeters, meters, inches, feet

  public static let fallback = Self.meters

  public var meters: Double {
    switch self {
    case .millimeters: 0.001
    case .centimeters: 0.01
    case .meters: 1
    case .inches: 0.0254
    case .feet: 0.3048
    }
  }
}

public enum UpAxis: String, StoredEnum {
  case y, z

  public static let fallback = Self.y
}
