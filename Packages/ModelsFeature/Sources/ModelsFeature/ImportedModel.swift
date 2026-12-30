import Foundation
import ScribelineStore

struct ImportedModel: Sendable {
  let name: String
  let usdz: URL
  let originals: Originals
  let size: ModelSize
  let unit: ModelUnit
  let upAxis: UpAxis

  struct Originals: Sendable {
    var folder: URL
    var names: [String]
  }

  func replace(_ model: ModelAsset, in database: any DatabaseWriter) async throws {
    let data = try Data(contentsOf: usdz, options: .mappedIfSafe)
    try await database.write { db in
      let file = try StoredFile.add(data, name: usdz.lastPathComponent, to: model.projectID, in: db)
      try ModelAsset.find(model.id).update {
        $0.name = name
        $0.usdzFileID = #bind(file.id)
        $0.width = size.width
        $0.height = size.height
        $0.depth = size.depth
        $0.sourceUnit = unit
        $0.upAxis = upAxis
      }
      .execute(db)
    }
  }

  @discardableResult
  func save(to projectID: Project.ID, in database: any DatabaseWriter) async throws -> ModelAsset {
    let model = try Data(contentsOf: usdz, options: .mappedIfSafe)
    let sources = try originals.names.map { name in
      (name: name, data: try Data(contentsOf: originals.folder.appending(path: name), options: .mappedIfSafe))
    }
    return try await database.write { db in
      let usdzFile = try StoredFile.add(model, name: usdz.lastPathComponent, to: projectID, in: db)
      let originalFiles = try sources.map { try StoredFile.add($0.data, name: $0.name, to: projectID, in: db) }
      let asset = ModelAsset(
        projectID: projectID,
        name: name,
        usdzFileID: usdzFile.id,
        originalFileIDs: originalFiles.isEmpty ? [usdzFile.id] : originalFiles.map(\.id),
        width: size.width,
        height: size.height,
        depth: size.depth,
        sourceUnit: unit,
        upAxis: upAxis
      )
      try ModelAsset.insert { asset }.execute(db)
      return asset
    }
  }
}
