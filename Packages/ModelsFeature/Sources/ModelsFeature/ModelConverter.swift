import Foundation
import ModelIO
import RealityKit
import ScribelineStore

enum ModelConverter {
  @concurrent
  static func rawExtents(of source: URL) async throws -> SIMD3<Float> {
    extents(of: try readAsset(at: source))
  }

  @concurrent
  static func convert(_ source: URL, unit: ModelUnit, upAxis: UpAxis, to destination: URL) async throws -> ModelSize {
    let asset = try readAsset(at: source)
    guard let expected = ModelSize(extents: extents(of: asset), unit: unit, upAxis: upAxis) else {
      throw ModelImportError.unreadable
    }

    let root = MDLObject()
    root.name = "Model"
    root.transform = MDLTransform(matrix: float4x4(upAxis.rotation) * float4x4(diagonal: SIMD4(SIMD3(repeating: Float(unit.meters)), 1)))
    for case let mesh as MDLMesh in asset.childObjects(of: MDLMesh.self)
    where source.hasExtension("stl") || mesh.vertexAttributeData(forAttributeNamed: MDLVertexAttributeNormal) == nil {
      mesh.addNormals(withAttributeNamed: MDLVertexAttributeNormal, creaseThreshold: 0.8)
    }
    for index in 0..<asset.count {
      root.addChild(asset.object(at: index))
    }

    let output = MDLAsset()
    output.add(root)
    let usdc = destination.deletingPathExtension().appendingPathExtension("usdc")
    defer { try? FileManager.default.removeItem(at: usdc) }
    try output.export(to: usdc)
    MDLUtility.convert(toUSDZ: usdc, writeTo: destination)
    guard FileManager.default.fileExists(atPath: destination.path) else {
      throw ModelImportError.conversionFailed
    }

    let size = try await Self.size(of: destination)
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

  private static func readAsset(at url: URL) throws -> MDLAsset {
    var error: NSError?
    let asset = MDLAsset(url: url, vertexDescriptor: nil, bufferAllocator: nil, preserveTopology: false, error: &error)
    guard error == nil, asset.childObjects(of: MDLMesh.self).isEmpty == false else {
      throw ModelImportError.unreadable
    }
    asset.loadTextures()
    return asset
  }

  private static func extents(of asset: MDLAsset) -> SIMD3<Float> {
    let box = asset.boundingBox
    return box.maxBounds - box.minBounds
  }
}
