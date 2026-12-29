import RoomPlanning
import ScribelineStore
import SwiftUI
import Testing

@testable import RoomScanFeature

@MainActor
@Suite struct ScreenTests {
  @Test func screensLayOutWithSampleData() async throws {
    let database = try appDatabase()
    try await database.write(SampleData.insert)
    let empty = Room(projectID: SampleData.floor.id, name: "Hall")
    try await database.write { try Room.insert { empty }.execute($0) }

    try await withDependencies {
      $0.defaultDatabase = database
    } operation: {
      let state = try #require(try await database.read { try RoomPlanStore.load(SampleData.livingRoom.id, in: $0) })
      let planned = RoomPlanScreen(roomID: SampleData.livingRoom.id) { _ in EmptyView() }
      let unplanned = RoomPlanScreen(roomID: empty.id) { _ in EmptyView() }
      let screens: [(String, AnyView)] = [
        ("room", AnyView(NavigationStack { planned })),
        ("empty", AnyView(NavigationStack { unplanned })),
        ("editor", AnyView(RoomEditor(model: model(state, .wall(state.draft.walls[1].id))) { _ in AnyView(EmptyView()) })),
        ("editor-door", AnyView(RoomEditor(model: model(state, .opening(state.draft.walls[5].openings[0].id))) { _ in AnyView(EmptyView()) })),
        ("draw", AnyView(DrawRoomScreen(room: empty))),
        ("scan-tips", AnyView(ScanRoomScreen(room: empty) {})),
        ("scan-review", AnyView(ScanReview(imported: try ScanImporter.importScan(Scan.rectangle), room: empty))),
        ("3d", AnyView(RoomSceneView(draft: state.draft))),
        ("thumbnail", AnyView(PlanThumbnail(SampleData.livingRoom.shape))),
      ]
      for (name, screen) in screens {
        for scheme in [ColorScheme.light, .dark] {
          let image = try await render(screen, scheme: scheme)
          if let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] {
            let file = URL(filePath: folder).appending(path: "\(name)-\(scheme == .dark ? "dark" : "light").png")
            try #require(image.pngData()).write(to: file)
          }
        }
      }
    }
  }

  private func model(_ state: RoomPlanState, _ selection: PlanSelection) -> RoomPlanModel {
    let model = RoomPlanModel(state) { _, _ in }
    model.selection = selection
    return model
  }

  private func render(_ screen: AnyView, scheme: ColorScheme) async throws -> UIImage {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
    window.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
    window.rootViewController = UIHostingController(rootView: screen)
    window.isHidden = false
    window.layoutIfNeeded()
    try await Task.sleep(for: .milliseconds(500))
    return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
  }
}
