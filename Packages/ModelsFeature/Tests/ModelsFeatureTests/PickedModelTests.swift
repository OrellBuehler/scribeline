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

  @Test func findsTexturesWhereverTheMaterialFilePointsTo() async throws {
    let mtl = """
      newmtl Küche
      map_Kd -s 1 1 1 -clamp on ./Textures/Wood/oak.png\r
        map_Kd ..\\handle.jpg
      bump -bm 0.5 C:\\My Textures\\my oak.png
      map_Ks /Users/x/Griffstück.png

      """
    let obj = "# exported\nmtllib C:\\old\\wardrobe.mtl\nusemtl Küche\nv 0 0 0\n"
    let picked = try await PickedModel.copy([
      file("oak.PNG", "oak"),
      file("handle.jpg", "handle"),
      file("my oak.png", "bump"),
      file("Griffstück.png", "shine"),
      file("wardrobe.mtl", mtl),
      file("wardrobe.obj", obj),
    ])
    #expect(picked.names == ["wardrobe.obj", "oak.PNG", "handle.jpg", "my oak.png", "Griffstück.png", "wardrobe.mtl"])
    #expect(!picked.hasMissingFiles)
    #expect(try String(contentsOf: picked.model, encoding: .utf8) == obj)
    #expect(try String(contentsOf: picked.folder.appending(path: "wardrobe.mtl"), encoding: .utf8) == mtl)

    let source = picked.source.deletingLastPathComponent()
    #expect(
      try String(contentsOf: picked.source, encoding: .utf8)
        == "mtllib materials.mtl\n# exported\nusemtl Küche\nv 0 0 0\n")
    #expect(
      try String(contentsOf: source.appending(path: "materials.mtl"), encoding: .utf8) == """
        newmtl Küche
        map_Kd -s 1 1 1 -clamp on texture0.png
          map_Kd texture1.jpg
        bump -bm 0.5 texture2.png
        map_Ks texture3.png

        """)
    #expect(try String(contentsOf: source.appending(path: "texture2.png"), encoding: .utf8) == "bump")
  }

  @Test func keepsEveryLineOfALongFile() async throws {
    let vertices = (0..<20_000).map { "v \($0) 0 0" }
    let picked = try await PickedModel.copy([
      file("long.obj", (["mtllib long.mtl"] + vertices).joined(separator: "\n")), file("long.mtl", "newmtl a\n"),
    ])
    let lines = try String(contentsOf: picked.source, encoding: .utf8).split(separator: "\n")
    #expect(lines.map(String.init) == ["mtllib materials.mtl"] + vertices)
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
