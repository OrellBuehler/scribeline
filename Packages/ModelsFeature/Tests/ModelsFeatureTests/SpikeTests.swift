import QuickLookThumbnailing
import RealityKit
import ScribelineStore
import Testing
import UIKit
@testable import ModelsFeature

@MainActor
@Suite(.serialized)
struct SpikeTests {
  @Test func details() async throws {
    var lines: [String] = []
    func describe(_ entity: Entity, _ depth: Int = 0) {
      let pad = String(repeating: "  ", count: depth)
      lines.append("\(pad)\(entity.name) scale=\(entity.scale) rot=\(entity.orientation) pos=\(entity.position)")
      if let model = entity.components[ModelComponent.self] {
        lines.append("\(pad)  bounds=\(model.mesh.bounds) parts=\(model.mesh.expectedMaterialCount)")
        for case let material as PhysicallyBasedMaterial in model.materials {
          lines.append("\(pad)  tint=\(material.baseColor.tint) texture=\(material.baseColor.texture != nil) culling=\(material.faceCulling) blending=\(material.blending)")
        }
      }
      for child in entity.children { describe(child, depth + 1) }
    }
    let folder = try BoxFiles.folder()
    let gallery = ProcessInfo.processInfo.environment["GALLERY_DIR"].map { URL(filePath: $0) }
    let wardrobe = try await WardrobeFiles.draft().picked
    let sources: [(String, PickedModel)] = try await [
      ("obj", .copy([BoxFiles.obj(in: folder), folder.appending(path: "box.mtl")])),
      ("binary", .copy([BoxFiles.binarySTL(in: folder)])),
      ("ascii", .copy([BoxFiles.asciiSTL(in: folder)])),
      ("wardrobe", wardrobe),
    ]
    for (name, picked) in sources {
      let file = folder.appending(path: "\(name).usdz")
      do {
        let geometry = try await ModelConverter.read(picked)
        lines.append("===== \(name) extents=\(geometry.extents) parts=\(geometry.parts.count)")
        try USDZWriter.write(geometry, unit: .millimeters, upAxis: .y, to: file)
        let entity = try await Entity(contentsOf: file)
        lines.append("visual bounds=\(entity.visualBounds(relativeTo: nil))")
        describe(entity)
        let request = QLThumbnailGenerator.Request(
          fileAt: file, size: CGSize(width: 240, height: 240), scale: 2, representationTypes: .thumbnail)
        let image = try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).uiImage
        if let gallery { try image.pngData()?.write(to: gallery.appending(path: "thumbnail-\(name).png")) }
      } catch {
        lines.append("FAILED \(name): \(error) \((error as NSError).userInfo)")
      }
      if let gallery {
        try? FileManager.default.copyItem(at: file, to: gallery.appending(path: "\(name).usdz"))
        try lines.joined(separator: "\n").write(to: gallery.appending(path: "conversion.txt"), atomically: true, encoding: .utf8)
      }
    }
  }
}
