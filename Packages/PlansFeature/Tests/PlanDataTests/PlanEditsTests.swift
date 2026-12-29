import Foundation
import SQLiteData
import ScribelineCore
import Testing

@testable import PlanData

struct PlanEditsTests {
  let database: DatabaseQueue
  let project = Project(name: "Floor")
  let plan: Plan
  let edits: PlanEdits

  init() throws {
    let plan = Plan(
      projectID: project.id, title: "Ground floor", fileID: UUID(), kind: .pdf, pageWidth: 842, pageHeight: 595)
    database = try DatabaseQueue.plans()
    try database.write { [project] db in
      try Project.insert { project }.execute(db)
      try Plan.insert { plan }.execute(db)
    }
    self.plan = plan
    edits = PlanEdits(planID: plan.id, database: database)
  }

  private func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> PlanLine {
    PlanLine(start: PagePoint(x: x1, y: y1), end: PagePoint(x: x2, y: y2))
  }

  private func scale(_ meters: Double) throws -> PlanScale {
    try #require(
      PlanScale(
        reference: ScaleReference(line: line(0, 0, 100, 0), length: .meters(meters)),
        check: ScaleReference(line: line(0, 0, 0, 50), length: .meters(meters / 2))
      ))
  }

  private var contents: PlanContents.Value {
    get throws { try database.read(PlanContents(planID: plan.id).fetch) }
  }

  @Test func measurementIsSavedAsEstimateOnThePlan() throws {
    try edits.setScale(scale(4))
    try edits.addMeasurement(line(10, 10, 60, 10), label: "Window wall")
    let measurement = try #require(try contents.estimates.first)
    #expect(measurement.label == "Window wall")
    #expect(measurement.length == .meters(2))
    #expect(measurement.status == .estimated)
    #expect(measurement.projectID == project.id)
    #expect(measurement.placement == .pageLine(from: PagePoint(x: 10, y: 10), to: PagePoint(x: 60, y: 10)))
  }

  @Test func nothingIsMeasuredWithoutAConfirmedScale() throws {
    try edits.addMeasurement(line(10, 10, 60, 10), label: "Window wall")
    #expect(try contents.estimates.isEmpty)
    #expect(try contents.estimate(for: line(10, 10, 60, 10)) == nil)
    #expect(throws: PlanEdits.Problem.scaleNotConfirmed) {
      try edits.setScale(#require(PlanScale(reference: scale(4).reference)))
    }
    #expect(try contents.plan?.scale == nil)
  }

  @Test func newScaleCorrectsEarlierEstimatesOnly() throws {
    try edits.setScale(scale(4))
    try edits.addMeasurement(line(10, 10, 60, 10), label: "Window wall")
    let taped = MeasuredLength(projectID: project.id, planID: plan.id, length: .meters(9), source: .tape)
    try database.write { try MeasuredLength.insert { taped }.execute($0) }
    try edits.setScale(scale(8))
    #expect(try contents.estimates.map(\.length) == [.meters(4)])
    #expect(try database.read { try MeasuredLength.find(taped.id).fetchOne($0) }?.length == .meters(9))
  }

  @Test func confirmedValueReplacesTheEstimate() throws {
    try edits.setScale(scale(4))
    try edits.addMeasurement(line(10, 10, 60, 10), label: "Window wall")
    let estimate = try #require(try contents.estimates.first)
    let taped = MeasuredLength(
      projectID: project.id, replacesID: estimate.id, length: .millimeters(1987), source: .tape)
    let lasered = MeasuredLength(
      projectID: project.id, replacesID: taped.id, length: .millimeters(1986.5), source: .laser)
    try database.write { db in
      try MeasuredLength.insert { [taped, lasered] }.execute(db)
    }
    #expect(try contents.latest(estimate).id == lasered.id)
    #expect(try contents.estimates.count == 1)
  }

  @Test func stepHasOnePinPerPlan() throws {
    let step = Step(projectID: project.id, title: "Lay the first row")
    try database.write { try Step.insert { step }.execute($0) }
    try edits.pin(step.id, at: PagePoint(x: 10, y: 20))
    try edits.pin(step.id, at: PagePoint(x: 30, y: 40))
    #expect(try contents.pins.map(\.point) == [PagePoint(x: 30, y: 40)])
    try edits.removePin(#require(try contents.pins.first).id)
    #expect(try contents.pins.isEmpty)
  }

  @Test func markupIsReplaced() async throws {
    try await edits.saveMarkup(Data([1]))
    try await edits.saveMarkup(Data([2]))
    #expect(try contents.markup?.data == Data([2]))
  }

  @Test func measurementsAndPlanCanBeRenamed() throws {
    try edits.setScale(scale(4))
    try edits.addMeasurement(line(10, 10, 60, 10), label: "Window wall")
    let id = try #require(try contents.estimates.first).id
    try edits.renameMeasurement(id, to: "Door wall")
    try edits.rename(to: "First floor")
    #expect(try contents.estimates.map(\.label) == ["Door wall"])
    #expect(try contents.plan?.title == "First floor")
    try edits.deleteMeasurement(id)
    #expect(try contents.estimates.isEmpty)
  }

  @Test func contentsOfADeletedPlanAreEmpty() throws {
    try database.write { try Plan.find(plan.id).delete().execute($0) }
    #expect(try contents.plan == nil)
  }
}
