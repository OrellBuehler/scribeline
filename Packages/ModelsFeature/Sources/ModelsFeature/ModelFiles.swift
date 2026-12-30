import Foundation
import ScribelineStore
import UniformTypeIdentifiers

struct PickedModel: Sendable {
  let folder: URL
  let model: URL
  let companions: [URL]

  static let modelExtensions = ["usdz", "obj", "stl"]
  static let companionExtensions = ["mtl", "png", "jpg", "jpeg"]
  static let contentTypes = (modelExtensions + companionExtensions).compactMap { UTType(filenameExtension: $0) }

  var needsConversion: Bool { !model.hasExtension("usdz") }
  var names: [String] { ([model] + companions).map(\.lastPathComponent) }

  @concurrent
  static func copy(_ urls: [URL]) async throws -> PickedModel {
    let models = urls.filter { modelExtensions.contains($0.pathExtension.lowercased()) }
    guard let model = models.first else { throw ModelImportError.noModel }
    guard models.count == 1 else { throw ModelImportError.severalModels }
    let companions = model.hasExtension("obj") ? urls.filter { $0 != model } : []
    let folder = newFolder()
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      return try PickedModel(([model] + companions).map { try copy($0, to: folder) }, in: folder)
    } catch {
      try? FileManager.default.removeItem(at: folder)
      throw error
    }
  }

  @concurrent
  static func copy(_ model: ModelAsset, from database: any DatabaseReader) async throws -> PickedModel {
    let folder = newFolder()
    do {
      guard let files = try await database.copyFiles(model.originalFileIDs, to: folder) else {
        throw ModelImportError.notDownloaded
      }
      return try PickedModel(files, in: folder)
    } catch {
      try? FileManager.default.removeItem(at: folder)
      throw error
    }
  }

  private init(_ files: [URL], in folder: URL) throws {
    guard let model = files.first(where: { Self.modelExtensions.contains($0.pathExtension.lowercased()) }) else {
      throw ModelImportError.noModel
    }
    self.folder = folder
    self.model = model
    companions = files.filter { $0 != model }
  }

  func discard() {
    try? FileManager.default.removeItem(at: folder)
  }

  private static func newFolder() -> URL {
    FileManager.default.temporaryDirectory
      .appending(path: "model-import-\(UUID().uuidString)", directoryHint: .isDirectory)
  }

  private static func copy(_ url: URL, to folder: URL) throws -> URL {
    #if canImport(Darwin)
      let isScoped = url.startAccessingSecurityScopedResource()
      defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
    #endif
    let copy = folder.appending(path: url.lastPathComponent, directoryHint: .notDirectory)
    try FileManager.default.copyItem(at: url, to: copy)
    return copy
  }
}

extension URL {
  func hasExtension(_ name: String) -> Bool {
    pathExtension.lowercased() == name
  }
}
