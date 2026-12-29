import Foundation
import StructuredQueries

@Table
public struct MeasuredLength: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var projectID: Project.ID
  public var roomID: Room.ID?
  public var planID: Plan.ID?
  public var photoID: Photo.ID?
  public var replacesID: MeasuredLength.ID?
  public var label: String
  public var note: String
  public var length: Length
  public var source: MeasurementSource
  public var deviceName: String?
  public var measuringEdge: MeasuringEdge?
  @Column(as: MeasurementPlacement?.JSONRepresentation.self)
  public var placement: MeasurementPlacement?
  public var measuredAt: Date

  public init(
    id: UUID = UUID(),
    projectID: Project.ID,
    roomID: Room.ID? = nil,
    planID: Plan.ID? = nil,
    photoID: Photo.ID? = nil,
    replacesID: MeasuredLength.ID? = nil,
    label: String = "",
    note: String = "",
    length: Length,
    source: MeasurementSource,
    deviceName: String? = nil,
    measuringEdge: MeasuringEdge? = nil,
    placement: MeasurementPlacement? = nil,
    measuredAt: Date = Date()
  ) {
    self.id = id
    self.projectID = projectID
    self.roomID = roomID
    self.planID = planID
    self.photoID = photoID
    self.replacesID = replacesID
    self.label = label
    self.note = note
    self.length = length
    self.source = source
    self.deviceName = deviceName
    self.measuringEdge = measuringEdge
    self.placement = placement
    self.measuredAt = measuredAt
  }

  public var status: MeasurementStatus { source.status }

  public func formatted(_ unit: LengthUnit = .millimeters, locale: Locale = .autoupdatingCurrent) -> String {
    let text = length.formatted(unit, locale: locale)
    return status == .estimated ? "≈\u{00A0}\(text)" : text
  }
}

public enum MeasurementSource: String, StoredEnum {
  case tape, laser, scan, lidarPhoto, plan, other

  public static let fallback = Self.other

  public var status: MeasurementStatus {
    switch self {
    case .tape, .laser: .confirmed
    case .scan, .lidarPhoto, .plan, .other: .estimated
    }
  }

  public static var confirmed: [Self] { allCases.filter { $0.status == .confirmed } }
}

public enum MeasurementStatus: Hashable, Sendable {
  case estimated, confirmed
}

public enum MeasuringEdge: String, StoredEnum {
  case front, back, tripod, unknown

  public static let fallback = Self.unknown
}

public enum MeasurementPlacement: Hashable, Codable, Sendable {
  case wallLength(Wall.ID)
  case wallStartHeight(Wall.ID)
  case wallEndHeight(Wall.ID)
  case openingOffset(Opening.ID)
  case openingWidth(Opening.ID)
  case openingHeight(Opening.ID)
  case openingSillHeight(Opening.ID)
  case roomLine(from: RoomPoint, to: RoomPoint)
  case pageLine(from: PagePoint, to: PagePoint)
}
