import ScribelineStore
import ScribelineUI
import SwiftUI
import Testing
import UIKit

@testable import ExportData
@testable import ProjectExport

@MainActor
@Suite(.serialized)
struct ScreenTests {
  @Test func packsAndOffersTheZIP() async throws {
    try await render("export", in: try await databaseWithPhotos()) { ExportView(project: SampleData.floor) }
  }

  @Test func showsMissingFiles() async throws {
    let database = try appDatabase()
    try await database.write { db in
      try SampleData.insert(in: db)
      try StoredFile.insert { StoredFile(projectID: SampleData.floor.id, name: "Plan.pdf", byteCount: 9) }.execute(db)
    }
    try await render("export-missing-files", in: database) { ExportView(project: SampleData.floor) }
  }

  @Test func showsAFailure() async throws {
    try await render("export-failure", in: try appDatabase()) { ExportView(project: SampleData.floor) }
  }

  @Test func showsWhatIsImported() async throws {
    let database = try await databaseWithPhotos()
    try await database.write { db in
      try StoredFile.insert { StoredFile(projectID: SampleData.floor.id, name: "Plan.pdf", byteCount: 9) }.execute(db)
    }
    let export = try await database.exportProject(SampleData.floor.id)
    try await render("import", in: try appDatabase()) { ImportView(source: export.url) { _ in } }
  }

  @Test func saysWhyAZIPIsRefused() async throws {
    let url = URL.temporaryDirectory.appending(path: "photos.zip")
    try Data("photos".utf8).write(to: url)
    try await render("import-refused", in: try appDatabase()) { ImportView(source: url) { _ in } }
  }

  private func databaseWithPhotos() async throws -> any DatabaseWriter {
    let database = try appDatabase()
    try await database.write { db in
      try SampleData.insert(in: db)
      for _ in 0..<3 {
        let file = try StoredFile.add(Data(count: 2_400_000), name: "Photo.jpg", to: SampleData.floor.id, in: db)
        try Photo.insert { Photo(projectID: SampleData.floor.id, fileID: file.id) }.execute(db)
      }
    }
    return database
  }

  private func render(
    _ name: String,
    in database: any DatabaseWriter,
    @ViewBuilder _ content: () -> some View
  ) async throws {
    let view = withDependencies {
      $0.defaultDatabase = database
    } operation: {
      content()
    }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
    window.rootViewController = UIHostingController(rootView: view.tint(.ink))
    window.isHidden = false
    for variant in Variant.allCases {
      window.overrideUserInterfaceStyle = variant == .dark ? .dark : .light
      window.traitOverrides.preferredContentSizeCategory = variant == .largeText ? .accessibilityLarge : .large
      window.layoutIfNeeded()
      try await Task.sleep(for: .seconds(1))
      window.layoutIfNeeded()
      let image = UIGraphicsImageRenderer(bounds: window.bounds).image { window.layer.render(in: $0.cgContext) }
      #expect(isDrawn(image), "\(name) \(variant)")
      guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { continue }
      try image.pngData()?.write(to: URL(filePath: folder).appending(path: "\(name)-\(variant).png"))
    }
  }

  private enum Variant: CaseIterable {
    case light, dark, largeText
  }

  private func isDrawn(_ image: UIImage) -> Bool {
    let size = CGSize(width: 40, height: 80)
    let small = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    guard let bytes = small.cgImage?.dataProvider?.data as Data? else { return false }
    return Set(bytes).count > 16
  }
}
