import Foundation
import ScribelineStore

package struct PlanContents: FetchKeyRequest {
  package struct Value: Sendable {
    package var plan: Plan?
    package var isMissing = false
    package var file: StoredFile?
    package var markup: PlanMarkup?
    package var pins: [PlanPin] = []
    package var steps: [Step] = []
    package var estimates: [MeasuredLength] = []
    package var replacements: [MeasuredLength.ID: MeasuredLength] = [:]

    package init() {}
  }

  package let planID: Plan.ID

  package init(planID: Plan.ID) {
    self.planID = planID
  }

  package func fetch(_ db: Database) throws -> Value {
    var value = Value()
    guard let plan = try Plan.find(planID).fetchOne(db) else {
      value.isMissing = true
      return value
    }
    value.plan = plan
    value.file = try StoredFile.find(plan.fileID).fetchOne(db)
    value.markup = try PlanMarkup.find(planID).fetchOne(db)
    value.pins = try PlanPin.where { $0.planID.eq(planID) }.fetchAll(db)
    value.steps = try Step.where { $0.projectID.eq(plan.projectID) }.order(by: \.position).fetchAll(db)
    value.estimates =
      try MeasuredLength
      .where { $0.planID.eq(planID) && $0.source.eq(MeasurementSource.plan) }
      .order(by: \.measuredAt)
      .fetchAll(db)
    for measurement
      in try MeasuredLength
      .where({ $0.projectID.eq(plan.projectID) && $0.replacesID.isNot(nil) })
      .order(by: \.measuredAt)
      .fetchAll(db)
    {
      value.replacements[measurement.replacesID!] = measurement
    }
    return value
  }
}

extension PlanContents.Value {
  package var scale: PlanScale? {
    guard let plan, let scale = PlanScale(plan), scale.status == .confirmed else { return nil }
    return scale
  }

  package func latest(_ measurement: MeasuredLength) -> MeasuredLength {
    var latest = measurement
    var seen: Set = [measurement.id]
    while let next = replacements[latest.id], seen.insert(next.id).inserted {
      latest = next
    }
    return latest
  }

  package func estimate(for line: PlanLine) -> MeasuredLength? {
    guard let plan, let length = scale?.length(of: line) else { return nil }
    return MeasuredLength(projectID: plan.projectID, planID: plan.id, length: length, source: .plan)
  }
}
