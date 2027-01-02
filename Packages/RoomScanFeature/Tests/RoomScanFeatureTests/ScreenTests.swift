import CoreImage
import RealityKit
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
    let scan = ScanProgress()
    scan.stop()
    scan.finish(Scan.rectangle, files: ScanFiles(scan: Data(), model: nil))
    let shot = try photo()
    let photo = try await database.write { db in
      let photo = try shot.save(to: SampleData.livingRoom, in: db)
      let line = PhotoLine(start: Vec2(150, 200), end: Vec2(650, 200))
      try MeasuredLength.insert { line.measurement(.meters(2.08), label: "Window", on: photo) }.execute(db)
      return photo
    }
    var sketch = RoomSketch()
    sketch.form = .free
    for corner in [Vec2(500, 500), Vec2(4500, 500), Vec2(4500, 3500)] { _ = sketch.outline.add(corner) }

    await useOutsideOfTasks(database)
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
        ("scan-review", AnyView(ScanRoomScreen(room: empty, drawInstead: {}, scan: scan))),
        ("photo", AnyView(NavigationStack { PhotoLengthsScreen(photoID: photo.id) { _ in EmptyView() } })),
        ("photo-marking", AnyView(try await marking(photo, in: database))),
        ("photo-camera", AnyView(MeasuredPhotoScreen(room: empty) { _ in EmptyView() })),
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
    try await draw(nil, AnyView(RoomSceneView(draft: draft)))
    for scheme in [ColorScheme.light, .dark] {
      guard let picture = try await render(draft, in: scheme) else { return }
      try save(picture, as: "3d-\(scheme == .dark ? "dark" : "light")")
    }
  }

  private func render(_ draft: RoomDraft, in scheme: ColorScheme) async throws -> UIImage? {
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .bgra8Unorm_srgb, width: 804, height: 804, mipmapped: false
    )
    descriptor.usage = [.renderTarget, .shaderRead]
    descriptor.storageMode = .private
    guard let device = MTLCreateSystemDefaultDevice(), let texture = device.makeTexture(descriptor: descriptor),
      let renderer = try? RealityRenderer()
    else { return nil }
    var environment = EnvironmentValues()
    environment.colorScheme = scheme
    let mesh = RoomMesh(draft)
    let orbit = Orbit()
    let camera = PerspectiveCamera()
    camera.camera = PerspectiveCameraComponent(near: 0.05, far: 500, fieldOfViewInDegrees: 45)
    camera.look(at: orbit.target(in: mesh.size), from: orbit.position(around: mesh.size), relativeTo: nil)
    for entity in RoomScene.entities(for: mesh, in: environment) + [camera] { renderer.entities.append(entity) }
    renderer.activeCamera = camera
    renderer.cameraSettings.isToneMappingEnabled = false
    try renderer.updateAndRender(deltaTime: 0.1, cameraOutput: .init(.singleProjection(colorTexture: texture)))
    try await Task.sleep(for: .seconds(1))
    let image = CIImage(mtlTexture: texture)?.oriented(.downMirrored)
    return image.flatMap { CIContext(mtlDevice: device).createCGImage($0, from: $0.extent) }.map { UIImage(cgImage: $0) }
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

  private func useOutsideOfTasks(_ database: any DatabaseWriter) async {
    await withCheckedContinuation { continuation in
      DispatchQueue.main.async {
        prepareDependencies { $0.defaultDatabase = database }
        continuation.resume()
      }
    }
  }

  private func photo() throws -> PhotoShot {
    let size = CGSize(width: 800, height: 600)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
      UIColor.systemGray4.setFill()
      context.fill(CGRect(origin: .zero, size: size))
      UIColor.systemTeal.setFill()
      context.fill(CGRect(x: 150, y: 120, width: 500, height: 300))
    }
    let depth = try #require(DepthMap(
      width: 160, height: 120, meters: Array(repeating: 2.5, count: 160 * 120),
      lens: .init(focal: Vec2(120, 120), center: Vec2(80, 60))
    ))
    return PhotoShot(image: try #require(image.jpegData(compressionQuality: 0.9)), depth: depth)
  }

  private func marking(_ photo: Photo, in database: any DatabaseReader) async throws -> PhotoLengths {
    let picture = try #require(try await DepthPicture.load(photo, from: database))
    var marking = PhotoMarking(imageSize: Vec2(picture.image.size))
    marking.place(Vec2(150, 120))
    marking.place(Vec2(650, 420))
    #expect(picture.depth.flatMap { marking.length(in: $0) } != nil)
    return PhotoLengths(
      photo: photo, picture: picture, rows: [], measure: { _ in AnyView(EmptyView()) }, marking: marking
    )
  }

  private func model(_ state: RoomPlanState, _ selection: PlanSelection) -> RoomPlanModel {
    let model = RoomPlanModel(state) { _, _ in }
    model.selection = selection
    return model
  }

  private enum Variant: CaseIterable {
    case light, dark, largeText
  }

  private func draw(_ name: String?, _ screen: AnyView) async throws {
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
      if let name { try save(image, as: "\(name)-\(variant)") }
    }
  }

  private func save(_ image: UIImage, as name: String) throws {
    guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { return }
    try #require(image.pngData()).write(to: URL(filePath: folder).appending(path: "\(name).png"))
  }
}
