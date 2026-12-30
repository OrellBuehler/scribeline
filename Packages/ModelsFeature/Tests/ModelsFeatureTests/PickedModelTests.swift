import Foundation
import Testing
@testable import ModelsFeature

struct PickedModelTests {
  let folder: URL

  init() throws {
    folder = try BoxFiles.folder()
  }

  private func file(_ name: String, _ text: String = "") throws -> URL {
    let url = folder.appending(path: name)
    try Data(text.utf8).write(to: url)
    return url
  }

  @Test func keepsPickedFilesUnchanged() async throws {
    let picked = try await PickedModel.copy([
      file("oak.png", "oak"), file("wardrobe.mtl", "newmtl oak"), file("wardrobe.obj", "v 0 0 0"),
    ])
    #expect(picked.names == ["wardrobe.obj", "oak.png", "wardrobe.mtl"])
    #expect(try picked.names.map { try String(contentsOf: picked.folder.appending(path: $0), encoding: .utf8) } == ["v 0 0 0", "oak", "newmtl oak"])
    #expect(try await PickedModel.copy([file("a.stl"), file("a.png")]).names == ["a.stl"])
  }

  @Test func asksForExactlyOneModel() async throws {
    let obj = try file("a.obj")
    let stl = try file("b.stl")
    let mtl = try file("a.mtl")
    await #expect(throws: ModelImportError.severalModels) { try await PickedModel.copy([obj, stl]) }
    await #expect(throws: ModelImportError.noModel) { try await PickedModel.copy([mtl]) }
  }
}
