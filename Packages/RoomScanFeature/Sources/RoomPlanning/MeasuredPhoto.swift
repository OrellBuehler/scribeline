import Foundation
import ScribelineStore

public struct PhotoShot: Hashable, Sendable {
  public var image: Data
  public var depth: DepthMap
  public var date: Date

  public init(image: Data, depth: DepthMap, date: Date = Date()) {
    self.image = image
    self.depth = depth
    self.date = date
  }

  @discardableResult
  public func save(to room: Room, in db: Database) throws -> Photo {
    let image = try StoredFile.add(image, name: "Photo.jpg", to: room.projectID, in: db)
    let depth = try StoredFile.add(try depth.data(), name: "Photo depth.plist", to: room.projectID, in: db)
    let photo = Photo(
      projectID: room.projectID, roomID: room.id, fileID: image.id, depthFileID: depth.id, takenAt: date
    )
    try Photo.insert { photo }.execute(db)
    return photo
  }
}

public struct PhotoLine: Hashable, Sendable {
  public var start: Vec2
  public var end: Vec2

  public init(start: Vec2, end: Vec2) {
    self.start = start
    self.end = end
  }

  public init?(_ row: MeasuredLength) {
    guard row.photoID != nil, case .pageLine(let from, let to) = row.placement else { return nil }
    start = Vec2(from.x, from.y)
    end = Vec2(to.x, to.y)
  }

  public func length(in map: DepthMap, imageSize: Vec2) -> PhotoLength? {
    map.length(
      from: Vec2(start.x / imageSize.x, start.y / imageSize.y), to: Vec2(end.x / imageSize.x, end.y / imageSize.y)
    )
  }

  public func measurement(_ length: Length, label: String, on photo: Photo, date: Date = Date()) -> MeasuredLength {
    MeasuredLength(
      projectID: photo.projectID,
      roomID: photo.roomID,
      photoID: photo.id,
      label: label,
      length: length,
      source: .lidarPhoto,
      placement: .pageLine(from: PagePoint(x: start.x, y: start.y), to: PagePoint(x: end.x, y: end.y)),
      measuredAt: date
    )
  }
}

public struct PhotoMarking: Hashable, Sendable {
  public let imageSize: Vec2
  public private(set) var ends: [Vec2] = []

  public init(imageSize: Vec2) {
    self.imageSize = imageSize
  }

  public var line: PhotoLine? {
    ends.count == 2 ? PhotoLine(start: ends[0], end: ends[1]) : nil
  }

  public func nearestEnd(to point: Vec2, within tolerance: Double = .infinity) -> Int? {
    ends.indices
      .filter { ends[$0].distance(to: point) <= tolerance }
      .min { ends[$0].distance(to: point) < ends[$1].distance(to: point) }
  }

  public mutating func place(_ point: Vec2) {
    if ends.count < 2 {
      ends.append(clamped(point))
    } else if let end = nearestEnd(to: point) {
      move(end, to: point)
    }
  }

  public mutating func move(_ end: Int, to point: Vec2) {
    guard ends.indices.contains(end) else { return }
    ends[end] = clamped(point)
  }

  public func length(in map: DepthMap) -> PhotoLength? {
    line?.length(in: map, imageSize: imageSize)
  }

  private func clamped(_ point: Vec2) -> Vec2 {
    Vec2(min(max(point.x, 0), imageSize.x - 1), min(max(point.y, 0), imageSize.y - 1))
  }
}

extension Photo {
  public func deleteWithEstimates(in db: Database) throws {
    try MeasuredLength
      .where { $0.photoID.eq(id) && $0.source.eq(MeasurementSource.lidarPhoto) }
      .delete()
      .execute(db)
    try Photo.find(id).delete().execute(db)
  }
}

extension Sequence<MeasuredLength> {
  public var notReplaced: [MeasuredLength] {
    let replaced = Set(compactMap(\.replacesID))
    return filter { !replaced.contains($0.id) }
  }
}
