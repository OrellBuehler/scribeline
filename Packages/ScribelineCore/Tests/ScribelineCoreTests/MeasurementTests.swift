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

  @Test func planScale() {
    var plan = Plan(projectID: UUID(), title: "EG", fileID: UUID(), kind: .pdf, pageWidth: 595, pageHeight: 842)
    let from = PagePoint(x: 100, y: 100)
    #expect(plan.length(from: from, to: PagePoint(x: 100, y: 200)) == nil)
    plan.scale = ScaleReference(from: from, to: PagePoint(x: 300, y: 100), length: .meters(4))
    #expect(plan.length(from: from, to: PagePoint(x: 100, y: 200)) == .meters(2))
    plan.scale?.to = from
    #expect(plan.length(from: from, to: PagePoint(x: 100, y: 200)) == nil)
  }
}
