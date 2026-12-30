import Foundation
import RealityKit
import ScribelineStore

enum ModelConverter {
  @concurrent
  static func read(_ picked: PickedModel) async throws -> ModelGeometry {
    try ModelGeometry(contentsOf: picked.model, companions: picked.companions)
  }

  @concurrent
  static func convert(
    _ geometry: ModelGeometry, unit: ModelUnit, upAxis: UpAxis, to destination: URL
  ) async throws -> ModelSize {
    guard let expected = ModelSize(extents: geometry.extents, unit: unit, upAxis: upAxis) else {
      throw ModelImportError.unreadable
    }
    try USDZWriter.write(geometry, unit: unit, upAxis: upAxis, to: destination)
    let size = try await size(of: destination)
    guard size.matches(expected) else { throw ModelImportError.wrongSize }
    return size
  }

  @MainActor
  static func size(of usdz: URL) async throws -> ModelSize {
    let entity = try await Entity(contentsOf: usdz)
    guard let size = ModelSize(extents: entity.visualBounds(relativeTo: nil).extents) else {
      throw ModelImportError.unreadable
    }
    return size
  }
}
