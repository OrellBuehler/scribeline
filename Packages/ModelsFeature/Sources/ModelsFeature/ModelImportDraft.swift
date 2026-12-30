import Foundation
import Observation
import RealityKit
import ScribelineStore

@MainActor @Observable
final class ModelImportDraft: Identifiable {
  let picked: PickedModel
  let preview: Entity
  var name: String
  var unit: ModelUnit
  var upAxis: UpAxis
  private let rawExtents: SIMD3<Float>

  var needsConversion: Bool { picked.needsConversion }

  var size: ModelSize? {
    ModelSize(extents: rawExtents, unit: unit, upAxis: upAxis)
  }

  init(_ picked: PickedModel) async throws {
    let extents: SIMD3<Float>
    let guess: ModelUnit
    let preview: Entity
    if picked.needsConversion {
      extents = try await ModelConverter.rawExtents(of: picked.source)
      guess = .guess(for: extents)
      let file = picked.folder.appending(path: "preview.usdz")
      try? FileManager.default.removeItem(at: file)
      _ = try await ModelConverter.convert(picked.source, unit: guess, upAxis: .y, to: file)
      preview = try await Entity(contentsOf: file)
    } else {
      preview = try await Entity(contentsOf: picked.model)
      extents = preview.visualBounds(relativeTo: nil).extents
      guess = .meters
    }
    guard ModelSize(extents: extents) != nil else { throw ModelImportError.unreadable }
    self.picked = picked
    self.preview = preview
    rawExtents = extents
    name = picked.model.deletingPathExtension().lastPathComponent
    unit = guess
    upAxis = picked.model.hasExtension("stl") ? .z : .y
  }

  func apply(_ model: ModelAsset) {
    name = model.name
    unit = model.sourceUnit
    upAxis = model.upAxis
  }

  func finish() async throws -> ImportedModel {
    let fileName = picked.model.deletingPathExtension().lastPathComponent
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    var usdz = picked.model
    guard var size else { throw ModelImportError.unreadable }
    if needsConversion {
      let folder = picked.folder.appending(path: "converted")
      try? FileManager.default.removeItem(at: folder)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      usdz = folder.appending(path: "\(fileName).usdz")
      size = try await ModelConverter.convert(picked.source, unit: unit, upAxis: upAxis, to: usdz)
    }
    return ImportedModel(
      name: trimmed.isEmpty ? fileName : trimmed,
      usdz: usdz,
      originals: .init(folder: picked.folder, names: needsConversion ? picked.names : []),
      size: size,
      unit: unit,
      upAxis: upAxis
    )
  }
}
