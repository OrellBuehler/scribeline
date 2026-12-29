import Foundation
import ScribelineStore
import Testing

@testable import MeasurementInput

@Suite struct MeasurementDraftTests {
  let now = Date(timeIntervalSince1970: 2_000_000)
  let earlier = Date(timeIntervalSince1970: 1_000_000)
  let laserValue = LengthEntry.LaserValue(length: .millimeters(2413), edge: .front, deviceName: "GLM")

  @Test func aNewDraftNeedsALength() {
    var draft = MeasurementDraft(projectID: UUID(), unit: .millimeters)
    #expect(draft.measurement(at: now) == nil)
    draft.entry.text = "2413"
    draft.label = " Niche, width at the bottom "
    let measurement = draft.measurement(at: now)
    #expect(measurement?.length == .millimeters(2413))
    #expect(measurement?.label == "Niche, width at the bottom")
    #expect(measurement?.source == .tape)
    #expect(measurement?.status == .confirmed)
    #expect(measurement?.measuredAt == now)
  }

  @Test func aLaserValueKeepsItsEdgeAndDeviceUntilItIsChangedByHand() {
    var draft = MeasurementDraft(projectID: UUID(), unit: .millimeters)
    draft.entry.take(laserValue)
    var measurement = draft.measurement(at: now)
    #expect(measurement?.source == .laser)
    #expect(measurement?.measuringEdge == .front)
    #expect(measurement?.deviceName == "GLM")

    draft.entry.text = "2414"
    measurement = draft.measurement(at: now)
    #expect(measurement?.source == .tape)
    #expect(measurement?.measuringEdge == nil)
    #expect(measurement?.deviceName == nil)
  }

  @Test func choosingAnotherSourceDropsTheLaserDetails() {
    var draft = MeasurementDraft(projectID: UUID(), unit: .millimeters)
    draft.entry.take(laserValue)
    draft.source = .plan
    let measurement = draft.measurement(at: now)
    #expect(measurement?.length == .millimeters(2413))
    #expect(measurement?.source == .plan)
    #expect(measurement?.status == .estimated)
    #expect(measurement?.deviceName == nil)
  }

  @Test func aReplacementIsAlwaysConfirmed() {
    let scanned = MeasuredLength(
      projectID: UUID(),
      roomID: UUID(),
      label: "Window wall",
      note: "From the scan",
      length: .meters(2.45),
      source: .scan,
      placement: .wallLength(UUID()),
      measuredAt: earlier
    )
    var draft = MeasurementDraft(replacing: scanned, unit: .millimeters)
    #expect(draft.sources == [.tape, .laser])
    #expect(draft.measurement(at: now) == nil)
    draft.entry.text = "2413"
    let measurement = draft.measurement(at: now)
    #expect(measurement?.id != scanned.id)
    #expect(measurement?.replacesID == scanned.id)
    #expect(measurement?.status == .confirmed)
    #expect(measurement?.label == scanned.label)
    #expect(measurement?.note == "")
    #expect(measurement?.roomID == scanned.roomID)
    #expect(measurement?.placement == scanned.placement)
  }

  @Test func editingKeepsWhatWasNotChanged() {
    let original = MeasuredLength(
      projectID: UUID(),
      label: "Depth",
      length: .millimeters(600.5),
      source: .laser,
      deviceName: "GLM",
      measuringEdge: .back,
      measuredAt: earlier
    )
    var draft = MeasurementDraft(editing: original, unit: .centimeters)
    #expect(draft.measurement(at: now) == original)
    draft.note = "Behind the pipe"
    #expect(draft.measurement(at: now)?.measuredAt == earlier)
    draft.entry.text = "60"
    #expect(draft.measurement(at: now)?.measuredAt == now)
    #expect(draft.measurement(at: now)?.id == original.id)
    #expect(draft.measurement(at: now)?.source == .laser)
    #expect(draft.measurement(at: now)?.deviceName == nil)
    #expect(draft.measurement(at: now)?.measuringEdge == nil)
  }

  @Test func choosingTheOldSourceAgainKeepsTheLaserDetails() {
    let original = MeasuredLength(
      projectID: UUID(),
      length: .meters(1),
      source: .laser,
      deviceName: "GLM",
      measuringEdge: .back,
      measuredAt: earlier
    )
    var draft = MeasurementDraft(editing: original, unit: .meters)
    draft.source = .tape
    #expect(draft.measurement(at: now)?.deviceName == nil)
    draft.source = .laser
    #expect(draft.measurement(at: now) == original)
  }

  @Test(arguments: MeasurementSource.allCases)
  func editingNeverTurnsAnEstimateIntoAConfirmedValue(source: MeasurementSource) {
    let original = MeasuredLength(projectID: UUID(), length: .meters(1), source: source)
    let draft = MeasurementDraft(editing: original, unit: .meters)
    #expect(draft.sources.allSatisfy { $0.status == original.status })
  }

  @Test func changingOnlyTheUnitKeepsTheLengthAndDate() {
    let original = MeasuredLength(projectID: UUID(), length: .millimeters(600), source: .tape, measuredAt: earlier)
    var draft = MeasurementDraft(editing: original, unit: .millimeters)
    draft.entry.unit = .centimeters
    #expect(draft.measurement(at: now) == original)
  }

  @Test func movingAMeasurementDropsItsPlacement() {
    let line = MeasurementPlacement.pageLine(from: PagePoint(x: 0, y: 0), to: PagePoint(x: 1, y: 1))
    let original = MeasuredLength(projectID: UUID(), planID: UUID(), length: .meters(1), source: .plan, placement: line)
    var draft = MeasurementDraft(editing: original, unit: .meters)
    draft.roomID = UUID()
    #expect(draft.measurement(at: now)?.placement == line)
    draft.planID = UUID()
    #expect(draft.measurement(at: now)?.placement == nil)
  }
}

@Suite struct MeasurementHistoryTests {
  @Test func onlyTheNewestValueIsCurrent() {
    let project = UUID()
    let scan = MeasuredLength(projectID: project, length: .meters(2.45), source: .scan)
    let tape = MeasuredLength(projectID: project, replacesID: scan.id, length: .meters(2.41), source: .tape)
    let laser = MeasuredLength(projectID: project, replacesID: tape.id, length: .meters(2.413), source: .laser)
    let other = MeasuredLength(projectID: project, length: .meters(1), source: .tape)
    let all = [scan, tape, laser, other]
    #expect(all.current == [laser, other])
    #expect(all.replaced(by: laser) == [tape, scan])
    #expect(all.replaced(by: other).isEmpty)
    #expect(all.newest(from: scan.id) == laser)
    #expect(all.newest(from: other.id) == other)
    #expect(all.newest(from: UUID()) == nil)
  }

  @Test func aLoopInTheHistoryEnds() {
    let project = UUID()
    let first = UUID()
    let second = UUID()
    let a = MeasuredLength(id: first, projectID: project, replacesID: second, length: .meters(1), source: .tape)
    let b = MeasuredLength(id: second, projectID: project, replacesID: first, length: .meters(2), source: .tape)
    #expect([a, b].replaced(by: a) == [b])
    #expect([a, b].newest(from: first) != nil)
  }
}
