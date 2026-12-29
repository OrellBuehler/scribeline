import Foundation

public enum MeasurementPlacement: Hashable, Sendable {
  case ceilingHeight
  case wallLength(Wall.ID)
  case wallStartHeight(Wall.ID)
  case wallEndHeight(Wall.ID)
  case openingOffset(Opening.ID)
  case openingWidth(Opening.ID)
  case openingHeight(Opening.ID)
  case openingSillHeight(Opening.ID)
  case roomLine(from: RoomPoint, to: RoomPoint)
  case pageLine(from: PagePoint, to: PagePoint)
  case unknown
}

extension MeasurementPlacement: Codable {
  private enum CodingKeys: CodingKey {
    case kind, id, from, to
  }

  private enum Kind: String, Codable {
    case ceilingHeight, wallLength, wallStartHeight, wallEndHeight
    case openingOffset, openingWidth, openingHeight, openingSillHeight
    case roomLine, pageLine, unknown
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    func id() throws -> UUID { try container.decode(UUID.self, forKey: .id) }

    switch Kind(rawValue: try container.decode(String.self, forKey: .kind)) {
    case .ceilingHeight: self = .ceilingHeight
    case .wallLength: self = .wallLength(try id())
    case .wallStartHeight: self = .wallStartHeight(try id())
    case .wallEndHeight: self = .wallEndHeight(try id())
    case .openingOffset: self = .openingOffset(try id())
    case .openingWidth: self = .openingWidth(try id())
    case .openingHeight: self = .openingHeight(try id())
    case .openingSillHeight: self = .openingSillHeight(try id())
    case .roomLine:
      self = .roomLine(
        from: try container.decode(RoomPoint.self, forKey: .from),
        to: try container.decode(RoomPoint.self, forKey: .to)
      )
    case .pageLine:
      self = .pageLine(
        from: try container.decode(PagePoint.self, forKey: .from),
        to: try container.decode(PagePoint.self, forKey: .to)
      )
    case .unknown, nil: self = .unknown
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    func encode(_ kind: Kind, id: UUID) throws {
      try container.encode(kind, forKey: .kind)
      try container.encode(id, forKey: .id)
    }
    func encode(_ kind: Kind, from: some Encodable, to: some Encodable) throws {
      try container.encode(kind, forKey: .kind)
      try container.encode(from, forKey: .from)
      try container.encode(to, forKey: .to)
    }

    switch self {
    case .ceilingHeight: try container.encode(Kind.ceilingHeight, forKey: .kind)
    case .wallLength(let id): try encode(.wallLength, id: id)
    case .wallStartHeight(let id): try encode(.wallStartHeight, id: id)
    case .wallEndHeight(let id): try encode(.wallEndHeight, id: id)
    case .openingOffset(let id): try encode(.openingOffset, id: id)
    case .openingWidth(let id): try encode(.openingWidth, id: id)
    case .openingHeight(let id): try encode(.openingHeight, id: id)
    case .openingSillHeight(let id): try encode(.openingSillHeight, id: id)
    case .roomLine(let from, let to): try encode(.roomLine, from: from, to: to)
    case .pageLine(let from, let to): try encode(.pageLine, from: from, to: to)
    case .unknown: try container.encode(Kind.unknown, forKey: .kind)
    }
  }
}
