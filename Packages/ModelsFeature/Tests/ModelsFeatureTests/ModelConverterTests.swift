import Foundation
import RealityKit
import ScribelineStore
import simd
import Testing
import UIKit
@testable import ModelsFeature

@MainActor
struct ModelConverterTests {
  nonisolated static let sources: [@Sendable (URL) throws -> URL] = [BoxFiles.obj, BoxFiles.binarySTL, BoxFiles.asciiSTL]

  @Test(arguments: sources.indices, ModelUnit.choices)
  func keepsRealSize(source: Int, unit: ModelUnit) async throws {
    let folder = try BoxFiles.folder()
    let file = try Self.sources[source](folder)
    let output = folder.appending(path: "out.usdz")
    let size = try await ModelConverter.convert(file, unit: unit, upAxis: .y, to: output)
    let scale = unit.meters
    #expect(size.matches(ModelSize(width: .meters(100 * scale), depth: .meters(300 * scale), height: .meters(200 * scale))))
  }

  @Test func turnsZUpModelsUpright() async throws {
    let folder = try BoxFiles.folder()
    let output = folder.appending(path: "out.usdz")
    let size = try await ModelConverter.convert(BoxFiles.binarySTL(in: folder), unit: .millimeters, upAxis: .z, to: output)
    #expect(size.matches(ModelSize(width: .millimeters(100), depth: .millimeters(200), height: .millimeters(300))))
    #expect(size.formatted == "100 × 200 × 300\u{00A0}mm")
  }

  @Test(arguments: sources.indices)
  func givesEverySurfaceANormal(source: Int) async throws {
    let folder = try BoxFiles.folder()
    let output = folder.appending(path: "out.usdz")
    _ = try await ModelConverter.convert(Self.sources[source](folder), unit: .millimeters, upAxis: .y, to: output)
    let parts = try await components(in: Entity(contentsOf: output)).flatMap { $0.mesh.contents.models.flatMap { Array($0.parts) } }
    let normals = parts.flatMap { $0.normals?.elements ?? [] }
    #expect(!normals.isEmpty)
    #expect(normals.allSatisfy { abs(simd_length($0) - 1) < 0.01 })
  }

  @Test func keepsOBJColours() async throws {
    let folder = try BoxFiles.folder()
    let output = folder.appending(path: "out.usdz")
    _ = try await ModelConverter.convert(BoxFiles.obj(in: folder), unit: .millimeters, upAxis: .y, to: output)
    let colours = try await components(in: Entity(contentsOf: output)).flatMap(\.materials).compactMap { material -> [Int]? in
      guard let tint = (material as? PhysicallyBasedMaterial)?.baseColor.tint else { return nil }
      var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
      tint.getRed(&red, green: &green, blue: &blue, alpha: nil)
      return [red, green, blue].map { Int($0.rounded()) }
    }
    #expect(Set(colours) == [[1, 0, 0], [0, 0, 1]])
  }

  @Test func putsTexturesIntoTheConvertedFile() async throws {
    let folder = try BoxFiles.folder()
    let obj = folder.appending(path: "square.obj")
    let mtl = folder.appending(path: "square.mtl")
    let png = folder.appending(path: "oak.png")
    try "mtllib square.mtl\nv 0 0 0\nv 1 0 0\nv 1 1 0\nv 0 1 0\nvt 0 0\nvt 1 0\nvt 1 1\nvt 0 1\nusemtl oak\nf 1/1 2/2 3/3 4/4\n"
      .write(to: obj, atomically: true, encoding: .utf8)
    try "newmtl oak\nKd 1 1 1\nmap_Kd textures\\oak.png\n".write(to: mtl, atomically: true, encoding: .utf8)
    let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).pngData {
      UIColor.red.setFill()
      $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
    }
    try image.write(to: png)

    let picked = try await PickedModel.copy([obj, mtl, png])
    #expect(!picked.hasMissingFiles)
    let output = folder.appending(path: "out.usdz")
    _ = try await ModelConverter.convert(picked.source, unit: .meters, upAxis: .y, to: output)
    picked.discard()
    let material = try await components(in: Entity(contentsOf: output)).first?.materials.first as? PhysicallyBasedMaterial
    #expect(material?.baseColor.texture != nil)
  }

  @Test func rejectsFilesWithoutAShape() async throws {
    let folder = try BoxFiles.folder()
    let file = folder.appending(path: "empty.stl")
    try Data("not a model".utf8).write(to: file)
    await #expect(throws: ModelImportError.unreadable) {
      try await ModelConverter.convert(file, unit: .millimeters, upAxis: .y, to: folder.appending(path: "out.usdz"))
    }
  }

  private func components(in entity: Entity) -> [ModelComponent] {
    [entity.components[ModelComponent.self]].compactMap { $0 } + entity.children.flatMap { components(in: $0) }
  }
}
