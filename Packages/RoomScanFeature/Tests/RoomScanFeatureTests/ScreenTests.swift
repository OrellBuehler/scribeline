import RoomPlanning
import ScribelineStore
import ScribelineUI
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
    var sketch = RoomSketch()
    sketch.form = .free
    for corner in [Vec2(500, 500), Vec2(4500, 500), Vec2(4500, 3500)] { _ = sketch.outline.add(corner) }

    try await withDependencies {
      $0.defaultDatabase = database
    } operation: {
      let state = try #require(try await database.read { try RoomPlanStore.load(SampleData.livingRoom.id, in: $0) })
      let planned = RoomPlanScreen(roomID: SampleData.livingRoom.id) { _ in EmptyView() }
      let unplanned = RoomPlanScreen(roomID: empty.id) { _ in EmptyView() }
      let screens: [(String, AnyView)] = [
        ("room", AnyView(NavigationStack { planned })),
        ("empty", AnyView(NavigationStack { unplanned })),
        ("gone", AnyView(NavigationStack { RoomPlanScreen(roomID: UUID()) { _ in EmptyView() } })),
        ("editor", AnyView(RoomEditor(model: model(state, .wall(state.draft.walls[1].id))) { _ in AnyView(EmptyView()) })),
        ("editor-door", AnyView(RoomEditor(model: model(state, .opening(state.draft.walls[5].openings[0].id))) { _ in AnyView(EmptyView()) })),
        ("draw", AnyView(DrawRoomScreen(room: empty))),
        ("draw-free", AnyView(OutlineCanvas(sketch: .constant(sketch)))),
        ("scan-tips", AnyView(ScanRoomScreen(room: empty) {})),
        ("scan-camera", AnyView(ScanRoomScreen(room: empty, drawInstead: {}, scan: ScanProgress()))),
        ("scan-review", AnyView(ScanReview(imported: try ScanImporter.importScan(Scan.rectangle), room: empty))),
        ("thumbnail", AnyView(PlanThumbnail(SampleData.livingRoom.shape))),
      ]
      for (name, screen) in screens { try await draw(name, screen) }
    }
  }

  @Test func theFirstScanOfARoomIsSavedRightAway() async throws {
    let database = try appDatabase()
    try await database.write(SampleData.insert)
    let empty = Room(projectID: SampleData.floor.id, name: "Hall")
    try await database.write { try Room.insert { empty }.execute($0) }
    let scan = ScanProgress()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
    withDependencies {
      $0.defaultDatabase = database
    } operation: {
      window.rootViewController = UIHostingController(rootView: ScanRoomScreen(room: empty, drawInstead: {}, scan: scan))
    }
    window.isHidden = false
    window.layoutIfNeeded()
    scan.stop()
    scan.finish(Scan.rectangle, files: ScanFiles(scan: Data([1]), model: nil))
    var saved: Room?
    for _ in 0..<50 where saved?.shape == nil {
      try await Task.sleep(for: .milliseconds(100))
      window.layoutIfNeeded()
      saved = try await database.read { try Room.find(empty.id).fetchOne($0) }
    }
    #expect(saved?.shape?.walls.count == 4)
  }

  @Test func theRoomIsShownIn3D() async throws {
    let draft = try #require(SampleData.livingRoom.shape.flatMap(RoomDraft.init(shape:)))
    try await draw("3d", AnyView(RoomSceneView(draft: draft)))
  }

  @Test(arguments: [ColorScheme.light, .dark]) func plansAreDrawn(scheme: ColorScheme) throws {
    let state = try #require(RoomPlanState(room: SampleData.livingRoom, measurements: SampleData.measurements))
    let size = Vec2(402, 402)
    let viewport = PlanViewport(fitting: state.draft.bounds, in: size, padding: PlanArt.margin(textSize: 14))
    let views: [(String, AnyView)] = [
      ("plan", AnyView(RoomPlanDrawing(state: state, viewport: viewport, textSize: 14))),
      ("plan-editing", AnyView(RoomPlanDrawing(
        state: state, viewport: viewport, selection: .wall(state.draft.walls[1].id), showsHandles: true, textSize: 14
      ))),
    ]
    for (name, view) in views {
      let renderer = ImageRenderer(
        content: view.frame(width: size.x, height: size.y).background(.surface).environment(\.colorScheme, scheme)
      )
      renderer.scale = 2
      try save(try #require(renderer.uiImage), as: "\(name)-\(scheme == .dark ? "dark" : "light")")
    }
  }

  private func model(_ state: RoomPlanState, _ selection: PlanSelection) -> RoomPlanModel {
    let model = RoomPlanModel(state) { _, _ in }
    model.selection = selection
    return model
  }

  private enum Variant: CaseIterable {
    case light, dark, largeText
  }

  private func draw(_ name: String, _ screen: AnyView) async throws {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
    window.rootViewController = UIHostingController(rootView: screen)
    window.isHidden = false
    for variant in Variant.allCases {
      window.overrideUserInterfaceStyle = variant == .dark ? .dark : .light
      window.traitOverrides.preferredContentSizeCategory = variant == .largeText ? .accessibilityLarge : .large
      window.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(500))
      window.layoutIfNeeded()
      let image = UIGraphicsImageRenderer(bounds: window.bounds).image { window.layer.render(in: $0.cgContext) }
      try save(image, as: "\(name)-\(variant)")
    }
  }

  private func save(_ image: UIImage, as name: String) throws {
    guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { return }
    try #require(image.pngData()).write(to: URL(filePath: folder).appending(path: "\(name).png"))
  }
}
