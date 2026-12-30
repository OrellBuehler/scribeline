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
  private(set) var hasMissingFiles: Bool
  private let rawExtents: SIMD3<Float>
  private let geometry: ModelGeometry?

  var needsConversion: Bool { picked.needsConversion }

  var size: ModelSize? {
    ModelSize(extents: rawExtents, unit: unit, upAxis: upAxis)
  }

  init(_ picked: PickedModel) async throws {
    let extents: SIMD3<Float>
    let guess: ModelUnit
    let preview: Entity
    let geometry: ModelGeometry?
    if picked.needsConversion {
      let read = try await ModelConverter.read(picked)
      geometry = read
      extents = read.extents
      guess = .guess(for: extents)
      let file = picked.folder.appending(path: "preview.usdz")
      try? FileManager.default.removeItem(at: file)
      _ = try await ModelConverter.convert(read, unit: guess, upAxis: .y, to: file)
      preview = try await Entity(contentsOf: file)
    } else {
      geometry = nil
      preview = try await Entity(contentsOf: picked.model)
      extents = preview.visualBounds(relativeTo: nil).extents
      guess = .meters
    }
    guard ModelSize(extents: extents) != nil else { throw ModelImportError.unreadable }
    self.picked = picked
    self.preview = preview
    self.geometry = geometry
    hasMissingFiles = geometry?.isMissingFiles ?? false
    rawExtents = extents
    name = picked.model.deletingPathExtension().lastPathComponent
    unit = guess
    upAxis = picked.model.hasExtension("stl") ? .z : .y
  }

  func apply(_ model: ModelAsset) {
    name = model.name
    unit = model.sourceUnit
    upAxis = model.upAxis
    hasMissingFiles = false
  }

  func finish() async throws -> ImportedModel {
    let fileName = picked.model.deletingPathExtension().lastPathComponent
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    var usdz = picked.model
    guard var size else { throw ModelImportError.unreadable }
    if let geometry {
      let folder = picked.folder.appending(path: "converted")
      try? FileManager.default.removeItem(at: folder)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      usdz = folder.appending(path: "\(fileName).usdz")
      size = try await ModelConverter.convert(geometry, unit: unit, upAxis: upAxis, to: usdz)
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
