import MeasurementInput
import ScribelineStore
import SwiftUI
import Testing

@testable import MeasurementsFeature

@MainActor
@Suite struct ScreenTests {
  @Test func screensLayOutWithSampleData() async throws {
    let database = try appDatabase()
    try await database.write(SampleData.insert)
    let scanned = SampleData.measurements[1]

    try await withDependencies {
      $0.defaultDatabase = database
    } operation: {
      let screens: [(String, AnyView)] = [
        ("list", AnyView(NavigationStack { MeasurementsView(projectID: SampleData.floor.id) })),
        ("detail", AnyView(NavigationStack { MeasurementDetail(id: scanned.id, projectID: scanned.projectID) })),
        ("step", AnyView(NavigationStack { StepMeasurementView(SampleData.stepMeasurements[1]) })),
        ("new", AnyView(MeasurementEditor(draft: MeasurementDraft(projectID: scanned.projectID, unit: .millimeters)))),
        ("confirm", AnyView(MeasurementEditor(draft: MeasurementDraft(replacing: scanned, unit: .millimeters)))),
        ("laser", AnyView(LaserView(laser: LaserConnection()))),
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

  @Test func groupsCurrentMeasurementsByRoom() {
    let project = UUID()
    let kitchen = Room(projectID: project, name: "Kitchen")
    let empty = Room(projectID: project, name: "Hall")
    let scan = MeasuredLength(projectID: project, roomID: kitchen.id, length: .meters(2), source: .scan)
    let tape = MeasuredLength(projectID: project, roomID: kitchen.id, replacesID: scan.id, length: .meters(2), source: .tape)
    let guess = MeasuredLength(projectID: project, length: .meters(1), source: .other)
    let list = MeasurementList(measurements: [scan, tape, guess], rooms: [kitchen, empty])
    #expect(list.groups.map(\.name) == ["Kitchen", nil])
    #expect(list.groups.flatMap(\.measurements) == [tape, guess])
    #expect(list.estimatedCount == 1)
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
