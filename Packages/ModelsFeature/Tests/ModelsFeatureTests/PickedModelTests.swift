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

  @Test func putsTexturesWhereTheMaterialFileExpectsThem() async throws {
    let picked = try await PickedModel.copy([
      file("oak.PNG", "oak"),
      file("handle.jpg", "handle"),
      file("wardrobe.mtl", "newmtl oak\nmap_Kd -s 1 1 1 ./Textures/Wood/oak.png\nmap_Kd handle.jpg\r\nmap_Kd ../secret.png\n"),
      file("wardrobe.obj", "mtllib wardrobe.mtl\nv 0 0 0\n"),
      file("secret.png", "secret"),
    ])
    #expect(picked.names == ["wardrobe.obj", "wardrobe.mtl", "Textures/Wood/oak.png", "handle.jpg", "secret.png"])
    #expect(!picked.hasMissingFiles)
    for name in picked.names {
      #expect(FileManager.default.fileExists(atPath: picked.folder.appending(path: name).path))
    }
  }

  @Test func noticesMissingMaterials() async throws {
    let obj = try file("wardrobe.obj", "# exported\nmtllib wardrobe.mtl\n")
    let mtl = try file("wardrobe.mtl", "map_Kd oak.png\n")
    #expect(try await PickedModel.copy([obj]).hasMissingFiles)
    #expect(try await PickedModel.copy([obj, mtl]).hasMissingFiles)
    #expect(try await !PickedModel.copy([obj, mtl, file("oak.png")]).hasMissingFiles)
    #expect(try await !PickedModel.copy([file("plain.stl")]).hasMissingFiles)
  }

  @Test func asksForExactlyOneModel() async throws {
    let obj = try file("a.obj")
    let stl = try file("b.stl")
    let mtl = try file("a.mtl")
    await #expect(throws: ModelImportError.severalModels) { try await PickedModel.copy([obj, stl]) }
    await #expect(throws: ModelImportError.noModel) { try await PickedModel.copy([mtl]) }
  }
}
