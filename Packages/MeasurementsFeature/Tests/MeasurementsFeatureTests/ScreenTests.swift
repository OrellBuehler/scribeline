import MeasurementInput
import ScribelineStore
import ScribelineUI
import SwiftUI
import Testing
import UIKit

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
        for variant in Variant.allCases {
          let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
          window.overrideUserInterfaceStyle = variant == .dark ? .dark : .light
          window.traitOverrides.preferredContentSizeCategory = variant == .largeText ? .accessibilityLarge : .large
          window.rootViewController = UIHostingController(rootView: screen.tint(.ink))
          window.isHidden = false
          window.layoutIfNeeded()
          try await Task.sleep(for: .milliseconds(500))
          window.layoutIfNeeded()
          let image = UIGraphicsImageRenderer(bounds: window.bounds).image { window.layer.render(in: $0.cgContext) }
          #expect(isDrawn(image), "\(name) \(variant)")
          guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { continue }
          try image.pngData()?.write(to: URL(filePath: folder).appending(path: "\(name)-\(variant).png"))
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
