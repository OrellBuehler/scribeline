import Foundation
import StructuredQueries

@Table
public struct Project: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var name: String
  public var kind: ProjectKind
  public var status: ProjectStatus
  public var notes: String
  public var createdAt: Date

  public init(
    id: UUID = UUID(),
    name: String,
    kind: ProjectKind = .other,
    status: ProjectStatus = .planned,
    notes: String = "",
    createdAt: Date = Date()
  ) {
    self.id = id
    self.name = name
    self.kind = kind
    self.status = status
    self.notes = notes
    self.createdAt = createdAt
  }
}

public enum ProjectKind: String, StoredEnum {
  case floor, door, wardrobe, other

  public static let fallback = Self.other
}

public enum ProjectStatus: String, StoredEnum {
  case planned, active, done

  public static let fallback = Self.planned
}
