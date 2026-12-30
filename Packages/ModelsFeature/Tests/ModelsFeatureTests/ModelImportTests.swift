import Foundation
import ScribelineStore
import Testing
@testable import ModelsFeature

@MainActor
struct ModelImportTests {
  @Test func importsOBJWithItsMaterials() async throws {
    let folder = try BoxFiles.folder()
    let obj = try BoxFiles.obj(in: folder)
    let picked = try await PickedModel.copy([folder.appending(path: "box.mtl"), obj])
    let draft = try await ModelImportDraft(picked)
    #expect(!draft.hasMissingFiles)
    #expect(draft.name == "box")
    #expect(draft.unit == .millimeters)
    #expect(draft.upAxis == .y)

    draft.unit = .centimeters
    let result = try await draft.finish()
    #expect(result.size.matches(ModelSize(width: .meters(1), depth: .meters(3), height: .meters(2))))
    #expect(result.originals.names == ["box.obj", "box.mtl"])
    #expect(try Data(contentsOf: picked.model) == Data(contentsOf: obj))
  }

  @Test func importsUSDZUnchanged() async throws {
    let folder = try BoxFiles.folder()
    let usdz = folder.appending(path: "box.usdz")
    _ = try await ModelConverter.convert(ModelGeometry(contentsOf: BoxFiles.obj(in: folder)), unit: .millimeters, upAxis: .y, to: usdz)
    let draft = try await ModelImportDraft(PickedModel.copy([usdz]))
    #expect(!draft.needsConversion)
    let result = try await draft.finish()
    #expect(try Data(contentsOf: result.usdz) == Data(contentsOf: usdz))
    #expect(result.size.matches(ModelSize(width: .millimeters(100), depth: .millimeters(300), height: .millimeters(200))))
  }

  @Test func guessesTheUnit() {
    #expect(ModelUnit.guess(for: [600, 580, 2400]) == .millimeters)
    #expect(ModelUnit.guess(for: [0.6, 0.58, 2.4]) == .meters)
  }
}
