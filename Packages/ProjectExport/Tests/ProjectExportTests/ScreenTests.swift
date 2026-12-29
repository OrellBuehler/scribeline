import ScribelineStore
import ScribelineUI
import SwiftUI
import Testing
import UIKit

@testable import ProjectArchive
@testable import ProjectExport

@MainActor
@Suite(.serialized)
struct ScreenTests {
  @Test func packsAndOffersTheZIP() async throws {
    let database = try appDatabase()
    try await database.write(SampleData.insert)
    try await render("export", in: database)
  }

  @Test func showsMissingFiles() async throws {
    let database = try appDatabase()
    try await database.write { db in
      try SampleData.insert(in: db)
      try StoredFile.insert { StoredFile(projectID: SampleData.floor.id, name: "Plan.pdf", byteCount: 9) }.execute(db)
    }
    try await render("export-missing-files", in: database)
  }

  @Test func showsAFailure() async throws {
    try await render("export-failure", in: try appDatabase())
  }

  private func render(_ name: String, in database: any DatabaseWriter) async throws {
    let view = withDependencies {
      $0.defaultDatabase = database
    } operation: {
      ExportView(project: SampleData.floor)
    }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
    window.rootViewController = UIHostingController(rootView: view.tint(.ink))
    window.isHidden = false
    window.layoutIfNeeded()
    try await Task.sleep(for: .seconds(1))
    window.layoutIfNeeded()
    let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { return }
    try image.pngData()?.write(to: URL(filePath: folder).appending(path: "\(name).png"))
  }
}
