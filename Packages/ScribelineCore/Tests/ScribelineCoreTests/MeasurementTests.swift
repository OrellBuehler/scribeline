import Foundation
import Testing

@testable import ScribelineCore

@Suite struct MeasurementTests {
  @Test func onlyTapeAndLaserAreConfirmed() {
    #expect(MeasurementSource.confirmed == [.tape, .laser])
  }

  @Test func estimatesAreMarked() {
    let locale = Locale(identifier: "de_CH")
    let scanned = MeasuredLength(projectID: UUID(), length: .meters(2.35), source: .scan)
    let taped = MeasuredLength(projectID: UUID(), length: .meters(2.35), source: .tape)
    #expect(scanned.formatted(.meters, locale: locale) == "≈\u{00A0}2.35\u{00A0}m")
    #expect(taped.formatted(.meters, locale: locale) == "2.35\u{00A0}m")
  }

  @Test func unknownSourceFromNewerVersionCountsAsEstimated() throws {
    let source = try JSONDecoder().decode(MeasurementSource.self, from: Data(#""hologram""#.utf8))
    #expect(source == .other)
    #expect(source.status == .estimated)
  }

  @Test func placementsSurviveEncoding() throws {
    let id = UUID()
    let placements: [MeasurementPlacement] = [
      .ceilingHeight, .wallLength(id), .wallStartHeight(id), .wallEndHeight(id), .openingOffset(id), .openingWidth(id),
      .openingHeight(id), .openingSillHeight(id), .roomLine(from: .zero, to: RoomPoint(x: .meters(1), y: .meters(2))),
      .pageLine(from: PagePoint(x: 1.5, y: 2), to: PagePoint(x: 3, y: 4)), .unknown,
    ]
    let decoded = try JSONDecoder().decode([MeasurementPlacement].self, from: JSONEncoder().encode(placements))
    #expect(decoded == placements)
  }

  @Test func placementFromNewerVersionIsUnknown() throws {
    let json = Data(#"{"kind":"stairRise","id":"x","step":3}"#.utf8)
    #expect(try JSONDecoder().decode(MeasurementPlacement.self, from: json) == .unknown)
  }

  @Test func scaleNeedsTwoDifferentPoints() {
    let from = PagePoint(x: 100, y: 100)
    #expect(ScaleReference(from: from, to: PagePoint(x: 300, y: 100), length: .meters(4)).metersPerPageUnit == 0.02)
    #expect(ScaleReference(from: from, to: from, length: .meters(4)).metersPerPageUnit == nil)
  }
}
