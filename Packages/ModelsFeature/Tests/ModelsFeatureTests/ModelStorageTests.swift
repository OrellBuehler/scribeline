import Foundation
import ScribelineStore
import Testing
@testable import ModelsFeature

struct ModelStorageTests {
  let database: any DatabaseWriter
  let folder: URL

  init() throws {
    database = try appDatabase()
    try database.write(SampleData.insert)
    folder = try BoxFiles.folder()
  }

  private func file(_ name: String, _ text: String) throws -> URL {
    let url = folder.appending(path: name)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: url)
    return url
  }

  private func imported(originals: [String]) throws -> ImportedModel {
    ImportedModel(
      name: "Wardrobe",
      usdz: try file("wardrobe.usdz", "converted"),
      originals: .init(folder: folder, names: originals),
      size: ModelSize(width: .millimeters(1200), depth: .millimeters(600), height: .millimeters(2400)),
      unit: .centimeters,
      upAxis: .z
    )
  }

  @Test func keepsTheOriginalNextToTheConvertedFile() async throws {
    _ = try file("wardrobe.obj", "shape")
    _ = try file("textures/oak.png", "oak")
    let model = try await imported(originals: ["wardrobe.obj", "textures/oak.png"])
      .save(to: SampleData.wardrobe.id, in: database)

    let stored = try await database.read { try ModelAsset.find(model.id).fetchOne($0) }
    #expect(stored?.width == .millimeters(1200))
    #expect(stored?.depth == .millimeters(600))
    #expect(stored?.height == .millimeters(2400))
    #expect(stored?.sourceUnit == .centimeters)
    #expect(stored?.upAxis == .z)

    let usdzID = try #require(stored?.usdzFileID)
    let usdz = try #require(try await database.fileURL(for: usdzID))
    #expect(usdz.pathExtension == "usdz")
    #expect(try Data(contentsOf: usdz) == Data("converted".utf8))
    let out = folder.appending(path: "out")
    try await database.copyFiles(model.originalFileIDs, to: out)
    #expect(try Data(contentsOf: out.appending(path: "wardrobe.obj")) == Data("shape".utf8))
    #expect(try Data(contentsOf: out.appending(path: "textures/oak.png")) == Data("oak".utf8))
  }

  @Test func storesAUSDZOnceAndDeletesItWithTheModel() async throws {
    let model = try await imported(originals: []).save(to: SampleData.wardrobe.id, in: database)
    #expect(model.originalFileIDs == [model.usdzFileID])
    #expect(try await database.read { try StoredFile.fetchCount($0) } == 1)

    try await database.write { try ModelAsset.find(model.id).delete().execute($0) }
    #expect(try await database.read { try StoredFile.fetchCount($0) } == 0)
  }

  @Test func changingTheSizeReplacesOnlyTheConvertedFile() async throws {
    _ = try file("wardrobe.obj", "shape")
    let model = try await imported(originals: ["wardrobe.obj"])
      .save(to: SampleData.wardrobe.id, in: database)
    let corrected = ImportedModel(
      name: "Wardrobe",
      usdz: try file("wardrobe.usdz", "converted again"),
      originals: .init(folder: folder, names: []),
      size: ModelSize(width: .millimeters(120), depth: .millimeters(60), height: .millimeters(240)),
      unit: .millimeters,
      upAxis: .y
    )
    try await corrected.replace(model, in: database)

    let stored = try #require(try await database.read { try ModelAsset.find(model.id).fetchOne($0) })
    #expect(ModelSize(stored) == corrected.size)
    #expect(stored.sourceUnit == .millimeters)
    #expect(stored.upAxis == .y)
    #expect(stored.originalFileIDs == model.originalFileIDs)
    let files = try await database.read { try StoredFile.select(\.id).fetchAll($0) }
    #expect(Set(files) == Set(model.originalFileIDs + [try #require(stored.usdzFileID)]))
  }
}
