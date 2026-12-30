#if os(iOS)
import ScribelineStore
import ScribelineUI
import SwiftUI
import Testing
import UIKit

@testable import FloorPlanner

@MainActor
@Suite(.serialized)
struct ScreenRenderTests {
  private let room = SampleData.livingRoom
  private let covering = FloorCovering(
    roomID: SampleData.livingRoom.id, name: "Oak laminate", boardLength: .millimeters(1285),
    boardWidth: .millimeters(192), boardsPerPack: 9)

  @Test func planner() async throws {
    try await render("planner") { db in
      try measureWalls(in: db)
      try FloorCovering.insert { covering }.execute(db)
    } content: {
      FloorPlannerView(roomID: room.id) {}
    }
  }

  @Test func estimate() async throws {
    var covering = covering
    covering.direction = .diagonal
    try await render("planner-estimated") { db in
      try FloorCovering.insert { covering }.execute(db)
    } content: {
      FloorPlannerView(roomID: room.id) {}
    }
  }

  @Test func withoutPlanks() async throws {
    try await render("planner-empty") { _ in
    } content: {
      FloorPlannerView(roomID: room.id) {}
    }
  }

  @Test func planks() async throws {
    let draft = FloorCoveringDraft(covering, locale: Locale(identifier: "en"))
    try await render("planks") { _ in
    } content: {
      PlankView(draft: .constant(draft))
    }
  }

  @Test func cutList() async throws {
    let plan = try FloorPlan(shape: room.shape!, covering: covering)
    try await render("cuts") { _ in
    } content: {
      CutListView(plan: plan)
    }
  }

  private func measureWalls(in db: Database) throws {
    for segment in room.shape!.segments {
      try MeasuredLength.insert {
        MeasuredLength(
          projectID: room.projectID, roomID: room.id, length: segment.length, source: .tape,
          placement: .wallLength(segment.id))
      }
      .execute(db)
    }
  }

  private func sampleDatabase(_ prepare: (Database) throws -> Void) throws -> any DatabaseWriter {
    let database = try appDatabase()
    try database.write { db in
      try SampleData.insert(in: db)
      try prepare(db)
    }
    return database
  }

  private func render(
    _ name: String, prepare: (Database) throws -> Void, content: () -> some View
  ) async throws {
    let database = try sampleDatabase(prepare)
    try await withDependencies {
      $0.defaultDatabase = database
    } operation: {
      let screen = content()
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 1500))
      window.rootViewController = UIHostingController(rootView: NavigationStack { screen }.tint(.ink))
      window.isHidden = false
      for variant in Variant.allCases {
        window.overrideUserInterfaceStyle = variant == .dark ? .dark : .light
        window.traitOverrides.preferredContentSizeCategory = variant == .largeText ? .accessibilityLarge : .large
        window.layoutIfNeeded()
        try await Task.sleep(for: .seconds(1))
        window.layoutIfNeeded()
        var image = picture(of: window)
        for type in [UINavigationBar.self, UIControl.self] as [UIView.Type] where !isDrawn(image) {
          hide(type, in: window)
          image = picture(of: window)
        }
        #expect(isDrawn(image), "\(name) \(variant)")
        guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { continue }
        try image.pngData()?.write(to: URL(filePath: folder).appending(path: "\(name)-\(variant).png"))
      }
    }
  }

  private enum Variant: CaseIterable {
    case light, dark, largeText
  }

  private func picture(of window: UIWindow) -> UIImage {
    UIGraphicsImageRenderer(bounds: window.bounds).image { window.layer.render(in: $0.cgContext) }
  }

  private func hide(_ type: UIView.Type, in view: UIView) {
    for subview in view.subviews {
      if subview.isKind(of: type) { subview.isHidden = true } else { hide(type, in: subview) }
    }
  }

  private func isDrawn(_ image: UIImage) -> Bool {
    let size = CGSize(width: 40, height: 80)
    let small = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    guard let bytes = small.cgImage?.dataProvider?.data as Data? else { return false }
    return Set(bytes).count > 16
  }
}
#endif
