import Foundation
import StructuredQueries

public struct PagePoint: Hashable, Codable, Sendable {
  public var x: Double
  public var y: Double

  public init(x: Double, y: Double) {
    self.x = x
    self.y = y
  }

  public func distance(to other: PagePoint) -> Double {
    let dx = other.x - x
    let dy = other.y - y
    return (dx * dx + dy * dy).squareRoot()
  }
}

public struct ScaleReference: Hashable, Codable, Sendable {
  public var from: PagePoint
  public var to: PagePoint
  public var length: Length

  public init(from: PagePoint, to: PagePoint, length: Length) {
    self.from = from
    self.to = to
    self.length = length
  }

  public var metersPerPageUnit: Double? {
    let distance = from.distance(to: to)
    guard distance > 0, length > .zero else { return nil }
    return length.meters / distance
  }
}

@Table
public struct Plan: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var projectID: Project.ID
  public var roomID: Room.ID?
  public var title: String
  public var fileID: StoredFile.ID
  public var kind: PlanKind
  public var pageIndex: Int
  public var pageWidth: Double
  public var pageHeight: Double
  @Column(as: ScaleReference?.JSONRepresentation.self)
  public var scale: ScaleReference?
  @Column(as: ScaleReference?.JSONRepresentation.self)
  public var scaleCheck: ScaleReference?
  public var createdAt: Date

  public init(
    id: UUID = UUID(),
    projectID: Project.ID,
    roomID: Room.ID? = nil,
    title: String,
    fileID: StoredFile.ID,
    kind: PlanKind,
    pageIndex: Int = 0,
    pageWidth: Double,
    pageHeight: Double,
    scale: ScaleReference? = nil,
    scaleCheck: ScaleReference? = nil,
    createdAt: Date = Date()
  ) {
    self.id = id
    self.projectID = projectID
    self.roomID = roomID
    self.title = title
    self.fileID = fileID
    self.kind = kind
    self.pageIndex = pageIndex
    self.pageWidth = pageWidth
    self.pageHeight = pageHeight
    self.scale = scale
    self.scaleCheck = scaleCheck
    self.createdAt = createdAt
  }

  public func length(from: PagePoint, to: PagePoint) -> Length? {
    guard let metersPerPageUnit = scale?.metersPerPageUnit else { return nil }
    return Length(checking: from.distance(to: to) * metersPerPageUnit, in: .meters)
  }
}

public enum PlanKind: String, StoredEnum {
  case pdf, image

  public static let fallback = Self.image
}

@Table
public struct PlanMarkup: Identifiable, Hashable, Codable, Sendable {
  @Column(primaryKey: true)
  public let planID: Plan.ID
  public var data: Data

  public var id: Plan.ID { planID }

  public init(planID: Plan.ID, data: Data) {
    self.planID = planID
    self.data = data
  }
}

@Table
public struct PlanPin: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var planID: Plan.ID
  public var stepID: Step.ID
  public var x: Double
  public var y: Double

  public init(id: UUID = UUID(), planID: Plan.ID, stepID: Step.ID, at point: PagePoint) {
    self.id = id
    self.planID = planID
    self.stepID = stepID
    self.x = point.x
    self.y = point.y
  }

  public var point: PagePoint { PagePoint(x: x, y: y) }
}
