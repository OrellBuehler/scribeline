import Foundation
import ScribelineStore

private let fieldsAddedLater: [String: [String: any Sendable]] = [
  "purchases": ["purchasedQuantity": 0, "brand": "", "articleNumber": "", "details": ""]
]

extension ProjectManifest {
  init(shared json: Data) throws {
    struct Header: Decodable {
      let format: Int
    }
    guard let header = try? JSONDecoder().decode(Header.self, from: json),
      var records = try JSONSerialization.jsonObject(with: json) as? [String: Any]
    else { throw ImportError.notAProject }
    guard header.format == 1 else { throw ImportError.madeByNewerVersion }

    for (list, fields) in fieldsAddedLater {
      let existing = records[list] as? [[String: Any]] ?? []
      records[list] = existing.map { $0.merging(fields) { current, _ in current } }
    }
    var newIDs: [UUID: UUID] = [:]
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      try Date(decoder.singleValueContainer().decode(String.self), strategy: timestamp)
    }
    do {
      let data = try JSONSerialization.data(withJSONObject: checked(records, for: "", newIDs: &newIDs))
      self = try decoder.decode(ProjectManifest.self, from: data)
    } catch {
      throw ImportError.damaged
    }
    project.archivedAt = nil
  }

  mutating func forgetPaths(_ isMissing: (String) -> Bool) {
    for index in files.indices where files[index].path.map(isMissing) ?? false { files[index].path = nil }
    planDrawings.removeAll { isMissing($0.path) }
  }

  mutating func removeUnusable() {
    files.removeAll { $0.path == nil }
    let fileIDs = Set(files.map(\.id))
    func included(_ id: StoredFile.ID?) -> StoredFile.ID? { id.flatMap { fileIDs.contains($0) ? $0 : nil } }

    for index in rooms.indices {
      rooms[index].scanFileID = included(rooms[index].scanFileID)
      rooms[index].scanModelFileID = included(rooms[index].scanModelFileID)
      rooms[index].shape = rooms[index].shape.flatMap(\.usable)
    }
    photos.removeAll { !fileIDs.contains($0.fileID) }
    for index in photos.indices { photos[index].depthFileID = included(photos[index].depthFileID) }
    plans.removeAll {
      !fileIDs.contains($0.fileID) || $0.pageIndex < 0 || $0.pageWidth < 1 || $0.pageHeight < 1
    }
    for index in models.indices {
      models[index].usdzFileID = included(models[index].usdzFileID)
      models[index].originalFileIDs.removeAll { !fileIDs.contains($0) }
    }
    models.removeAll { $0.usdzFileID == nil && $0.originalFileIDs.isEmpty }
    for index in purchases.indices {
      purchases[index].imageFileID = included(purchases[index].imageFileID)
      if !["http", "https"].contains(purchases[index].link?.scheme?.lowercased()) { purchases[index].link = nil }
    }

    let photoIDs = Set(photos.map(\.id))
    let planIDs = Set(plans.map(\.id))
    planPins.removeAll { !planIDs.contains($0.planID) }
    planDrawings.removeAll { !planIDs.contains($0.planID) }
    for index in measurements.indices {
      if let id = measurements[index].photoID, !photoIDs.contains(id) { measurements[index].photoID = nil }
      if let id = measurements[index].planID, !planIDs.contains(id) { measurements[index].planID = nil }
      if case .pageLine = measurements[index].placement,
        measurements[index].photoID == nil, measurements[index].planID == nil
      {
        measurements[index].placement = nil
      }
    }
  }
}

private func checked(_ value: Any, for key: String, newIDs: inout [UUID: UUID]) throws -> Any {
  switch value {
  case let text as String:
    guard key == "id" || key.hasSuffix("ID") || key.hasSuffix("IDs"), let id = UUID(uuidString: text) else {
      let isShort = ["name", "title", "label"].contains(key)
      return String(text.unicodeScalars.prefix(isShort ? 500 : 100_000))
    }
    let newID = newIDs[id] ?? UUID()
    newIDs[id] = newID
    return newID.uuidString
  case let list as [Any]:
    guard list.count <= (["files", "photos"].contains(key) ? 20_000 : 5000) else { throw ImportError.damaged }
    return try list.map { try checked($0, for: key, newIDs: &newIDs) }
  case let object as [String: Any]:
    var object = object
    for (key, value) in object { object[key] = try checked(value, for: key, newIDs: &newIDs) }
    return object
  case let number as NSNumber:
    guard abs(number.doubleValue) <= 1_000_000_000 else { throw ImportError.damaged }
    return number
  default:
    return value
  }
}

extension RoomShape {
  fileprivate var usable: RoomShape? {
    let wallIDs = Set(walls.map(\.id))
    guard 3...500 ~= walls.count, wallIDs.count == walls.count, openings.count <= 500,
      walls.allSatisfy({ $0.heightBreaks.count <= 100 })
    else { return nil }
    var shape = self
    var openingIDs: Set<Opening.ID> = []
    shape.openings.removeAll { !wallIDs.contains($0.wallID) || !openingIDs.insert($0.id).inserted }
    return shape
  }
}
