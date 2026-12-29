import Foundation
import ScribelineStore
import UniformTypeIdentifiers

struct PickedModel: Sendable {
  let folder: URL
  let model: URL
  let names: [String]
  let hasMissingFiles: Bool

  static let modelExtensions = ["usdz", "obj", "stl"]
  static let companionExtensions = ["mtl", "png", "jpg", "jpeg"]
  static let contentTypes = (modelExtensions + companionExtensions).compactMap { UTType(filenameExtension: $0) }

  var needsConversion: Bool { !model.hasExtension("usdz") }

  @concurrent
  static func copy(_ urls: [URL]) async throws -> PickedModel {
    let models = urls.filter { modelExtensions.contains($0.pathExtension.lowercased()) }
    guard let model = models.first else { throw ModelImportError.noModel }
    guard models.count == 1 else { throw ModelImportError.severalModels }
    let companions = model.hasExtension("obj") ? urls.filter { $0 != model } : []

    let folder = newFolder()
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let modelCopy = try copy(model, to: folder, name: model.lastPathComponent)
      let materials = try companions.filter { $0.hasExtension("mtl") }.map {
        try copy($0, to: folder, name: $0.lastPathComponent)
      }
      let references = OBJReferences(model: modelCopy, materials: materials)
      let images = companions.filter { !$0.hasExtension("mtl") }.map { image in
        (image, references.path(for: image.lastPathComponent))
      }
      for (image, name) in images {
        try copy(image, to: folder, name: name)
      }
      return PickedModel(
        folder: folder,
        model: modelCopy,
        names: ([modelCopy] + materials).map(\.lastPathComponent) + images.map(\.1),
        hasMissingFiles: references.isMissingFiles(besides: urls.map(\.lastPathComponent))
      )
    } catch {
      try? FileManager.default.removeItem(at: folder)
      throw error
    }
  }

  static func copy(_ model: ModelAsset, from database: any DatabaseReader) async throws -> PickedModel {
    let folder = newFolder()
    guard
      let files = try await database.copyFiles(model.originalFileIDs, to: folder),
      let file = files.first(where: { modelExtensions.contains($0.pathExtension.lowercased()) })
    else {
      try? FileManager.default.removeItem(at: folder)
      throw ModelImportError.notDownloaded
    }
    return PickedModel(folder: folder, model: file, names: [], hasMissingFiles: false)
  }

  func discard() {
    try? FileManager.default.removeItem(at: folder)
  }

  private static func newFolder() -> URL {
    FileManager.default.temporaryDirectory
      .appending(path: "model-import-\(UUID().uuidString)", directoryHint: .isDirectory)
  }

  @discardableResult
  private static func copy(_ url: URL, to folder: URL, name: String) throws -> URL {
    #if canImport(Darwin)
      let isScoped = url.startAccessingSecurityScopedResource()
      defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
    #endif
    let copy = folder.appending(path: name, directoryHint: .notDirectory)
    try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: url, to: copy)
    return copy
  }
}

extension URL {
  func hasExtension(_ name: String) -> Bool {
    pathExtension.lowercased() == name
  }
}
