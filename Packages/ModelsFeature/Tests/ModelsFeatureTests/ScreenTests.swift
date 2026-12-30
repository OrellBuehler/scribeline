import RealityKit
import ScribelineStore
import SwiftUI
import Testing
@testable import ModelsFeature

@MainActor
@Suite(.serialized)
struct ScreenTests {
  @Test(arguments: [ColorScheme.light, .dark])
  func library(scheme: ColorScheme) async throws {
    let database = try await sampleDatabase()
    try await render("library", scheme: scheme, in: database) {
      NavigationStack { ModelsLibraryView(projectID: SampleData.wardrobe.id) }
    }
    try await render("library-empty", scheme: scheme, in: database) {
      NavigationStack { ModelsLibraryView(projectID: SampleData.floor.id) }
    }
  }

  @Test(arguments: [ColorScheme.light, .dark])
  func model(scheme: ColorScheme) async throws {
    let database = try await sampleDatabase()
    let model = try #require(try await database.read { try ModelAsset.fetchOne($0) })
    try await render("model", scheme: scheme, in: database) {
      NavigationStack { ModelDetailView(model: model) }
    }
  }

  @Test(arguments: [DynamicTypeSize.large, .accessibility2])
  func importing(size: DynamicTypeSize) async throws {
    let draft = try await WardrobeFiles.draft()
    draft.unit = .centimeters
    try await render("import-\(size)", scheme: .light, in: sampleDatabase()) {
      ModelImportView(draft: draft) { _ in }.dynamicTypeSize(size)
    }
  }

  private func sampleDatabase() async throws -> any DatabaseWriter {
    let database = try appDatabase()
    try await database.write(SampleData.insert)
    try await WardrobeFiles.draft().finish().save(to: SampleData.wardrobe.id, in: database)
    return database
  }

  private func render(
    _ name: String, scheme: ColorScheme, in database: any DatabaseWriter, @ViewBuilder content: () -> some View
  ) async throws {
    try await withDependencies {
      $0.defaultDatabase = database
    } operation: {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
      window.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
      window.rootViewController = UIHostingController(rootView: content())
      window.isHidden = false
      window.layoutIfNeeded()
      try await Task.sleep(for: .seconds(2))
      window.layoutIfNeeded()
      let image = UIGraphicsImageRenderer(bounds: window.bounds).image { window.layer.render(in: $0.cgContext) }
      #expect(isDrawn(image), "\(name) \(scheme)")
      guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { return }
      try image.pngData()?.write(to: URL(filePath: folder).appending(path: "\(name)-\(scheme).png"))
    }
  }

  private func isDrawn(_ image: UIImage) -> Bool {
    let size = CGSize(width: 40, height: 80)
    let small = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    guard let bytes = small.cgImage?.dataProvider?.data as Data? else { return false }
    return Set(bytes).count > 16
  }
}
