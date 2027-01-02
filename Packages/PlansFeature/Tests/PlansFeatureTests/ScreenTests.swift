import PaperKit
import PlanData
import ScribelineStore
import SwiftUI
import Testing
import UIKit

@testable import PlansFeature

@MainActor
@Suite(.serialized)
struct ScreenTests {
  private let database: any DatabaseWriter
  private let planID: Plan.ID
  private let edits: PlanEdits

  private let topWall = ScaleReference(line: Self.line(150, 120, 626, 120), length: .meters(8.4))
  private let leftWall = ScaleReference(line: Self.line(150, 120, 150, 415), length: .meters(5.2))

  init() async throws {
    database = try appDatabase()
    try await database.write(SampleData.insert)
    let file = try PlanFile(url: TestPlan.floorPlan(), title: "Ground floor")
    planID = try #require(
      try await PlanLibrary(projectID: SampleData.floor.id, database: database).add(file.newPlans(from: [0])).first
    )
    edits = PlanEdits(planID: planID, database: database)
  }

  @Test func planWithoutScale() async throws {
    try await render("viewer-no-scale") { PlanViewer(model: model()) }
  }

  @Test func planWithEverything() async throws {
    try await fill()
    try await render("viewer") { PlanViewer(model: model()) { _ in } }
  }

  @Test func firstScaleDistance() async throws {
    let model = model()
    model.start(.scale)
    try await render("scale-first") { PlanViewer(model: model) }
  }

  @Test func scaleLength() async throws {
    let model = model()
    model.start(.scale)
    place(topWall.line, in: model, model.placeScalePoint)
    #expect(model.setup.step == .referenceLength)
    #expect(!model.showsCrosshair)
    try await render("scale-length") { PlanViewer(model: model) }
  }

  @Test func secondScaleDistance() async throws {
    let model = model()
    model.start(.scale)
    place(topWall.line, in: model, model.placeScalePoint)
    model.enterScaleLength(topWall.length)
    look(at: leftWall.line.start, in: model)
    model.placeScalePoint()
    look(at: leftWall.line.end, in: model)
    try await render("scale-second") { PlanViewer(model: model) }
  }

  @Test(arguments: [5.2, 4.2]) func scaleResult(meters: Double) async throws {
    let model = model()
    model.start(.scale)
    place(topWall.line, in: model, model.placeScalePoint)
    model.enterScaleLength(topWall.length)
    place(leftWall.line, in: model, model.placeScalePoint)
    model.enterScaleLength(.meters(meters))
    let isConfirmed = meters == 5.2
    #expect(model.setup.step == (isConfirmed ? .confirmed : .mismatch))
    #expect(model.problem == nil)
    #expect(!model.showsCrosshair)
    try await render(isConfirmed ? "scale-confirmed" : "scale-mismatch") { PlanViewer(model: model) }
  }

  @Test func measuring() async throws {
    try await fill()
    let model = model()
    model.start(.measure)
    look(at: PagePoint(x: 434, y: 304), in: model)
    model.placeMeasurePoint()
    look(at: PagePoint(x: 622, y: 304), in: model)
    #expect(model.showsCrosshair)
    try await render("measure") { PlanViewer(model: model) }
    #expect(model.liveValue?.isConfirmed == false)
  }

  @Test func pinning() async throws {
    try await fill()
    let model = model()
    model.start(.pin)
    try await render("pin") { PlanViewer(model: model) }
  }

  @Test func planList() async throws {
    try await fill()
    let library = PlanLibrary(projectID: SampleData.floor.id, database: database)
    try await library.add(PlanFile(url: TestPlan.photo(), title: "Photo of a plan").newPlans(from: [0]))
    try await render("plans") { PlansView(projectID: SampleData.floor.id) { _ in } }
  }

  @Test func emptyPlanList() async throws {
    try await render("plans-empty") { PlansView(projectID: SampleData.wardrobe.id) { _ in } }
  }

  @Test func pagePicker() async throws {
    let file = try PlanFile(url: TestPlan.pdf(pages: 5), title: "House")
    try await render("pages", inNavigation: false) { PagePicker(file: file) { _ in } }
  }

  @Test func stepPicker() async throws {
    try await render("steps", inNavigation: false) {
      StepPicker(steps: SampleData.steps, pinned: [SampleData.steps[0].id]) { _ in }
    }
  }

  @Test func markupEditor() async throws {
    try await fill()
    let model = model()
    look(at: PagePoint(x: 388, y: 270), in: model)
    let url = try #require(try await database.fileURL(for: plan().fileID))
    try await model.startMarkup(on: PlanPage.load(from: url, pageIndex: 0))
    #expect(model.mode == .markup)
    try await render("markup") { PlanViewer(model: model) }
  }

  private static func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> PlanLine {
    PlanLine(start: PagePoint(x: x1, y: y1), end: PagePoint(x: x2, y: y2))
  }

  private func plan() async throws -> Plan {
    let plan = try await database.read { [planID] in try Plan.find(planID).fetchOne($0) }
    return try #require(plan)
  }

  private func model() -> PlanViewerModel {
    withDependencies {
      $0.defaultDatabase = database
    } operation: {
      PlanViewerModel(planID: planID)
    }
  }

  private func look(at point: PagePoint, in model: PlanViewerModel) {
    model.camera.move(to: point, viewport: PlanViewport(zoom: 0.6))
  }

  private func place(_ line: PlanLine, in model: PlanViewerModel, _ placePoint: () -> Void) {
    for point in [line.start, line.end] {
      look(at: point, in: model)
      placePoint()
    }
  }

  private func fill() async throws {
    try edits.setScale(#require(PlanScale(reference: topWall, check: leftWall)))
    try edits.addMeasurement(Self.line(154, 330, 427, 330), label: "Living room width")
    try edits.addMeasurement(Self.line(600, 124, 600, 297), label: "Kitchen depth")
    try edits.pin(SampleData.steps[0].id, at: PagePoint(x: 200, y: 200))
    try edits.pin(SampleData.steps[1].id, at: PagePoint(x: 340, y: 220))
    try edits.pin(SampleData.steps[2].id, at: PagePoint(x: 520, y: 380))
    var markup = PaperMarkup(bounds: CGRect(x: 0, y: 0, width: 842, height: 595))
    markup.insertNewShape(
      configuration: ShapeConfiguration(
        type: .ellipse,
        fillColor: nil,
        strokeColor: CGColor(srgbRed: 0, green: 0.3, blue: 0.9, alpha: 1),
        lineWidth: 4
      ),
      frame: CGRect(x: 225, y: 95, width: 130, height: 50)
    )
    try await edits.saveMarkup(markup.dataRepresentation())
  }

  private func render(_ name: String, inNavigation: Bool = true, screen: () -> some View) async throws {
    try await withDependencies {
      $0.defaultDatabase = database
    } operation: {
      let root = screen()
      let content = Group {
        if inNavigation { NavigationStack { root } } else { root }
      }
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
      window.rootViewController = UIHostingController(rootView: content.tint(.ink))
      window.isHidden = false
      for variant in Variant.allCases {
        window.overrideUserInterfaceStyle = variant == .dark ? .dark : .light
        window.traitOverrides.preferredContentSizeCategory = variant == .largeText ? .accessibilityLarge : .large
        window.layoutIfNeeded()
        try await Task.sleep(for: variant == .light ? .seconds(2) : .milliseconds(500))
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
