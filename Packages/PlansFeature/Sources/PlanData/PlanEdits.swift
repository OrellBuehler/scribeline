import Foundation
import SQLiteData
import ScribelineCore

package struct PlanEdits: Sendable {
  package enum Problem: Error {
    case scaleNotConfirmed
  }

  let planID: Plan.ID
  let database: any DatabaseWriter

  package init(planID: Plan.ID, database: any DatabaseWriter) {
    self.planID = planID
    self.database = database
  }

  package func rename(to title: String) throws {
    try database.write { db in
      try Plan.find(planID).update { $0.title = title }.execute(db)
    }
  }

  package func setScale(_ scale: PlanScale) throws {
    guard scale.status == .confirmed else { throw Problem.scaleNotConfirmed }
    try database.write { db in
      guard var plan = try Plan.find(planID).fetchOne(db) else { return }
      plan.scale = scale.reference
      plan.scaleCheck = scale.check
      try Plan.update(plan).execute(db)

      let measurements =
        try MeasuredLength
        .where { $0.planID.eq(planID) && $0.source.eq(MeasurementSource.plan) }
        .fetchAll(db)
      for var measurement in measurements {
        guard case .pageLine(let start, let end) = measurement.placement,
          let length = scale.length(of: PlanLine(start: start, end: end))
        else { continue }
        measurement.length = length
        try MeasuredLength.update(measurement).execute(db)
      }
    }
  }

  package func addMeasurement(_ line: PlanLine, label: String) throws {
    try database.write { db in
      guard let plan = try Plan.find(planID).fetchOne(db),
        let length = PlanScale(plan)?.length(of: line)
      else { return }
      try MeasuredLength.insert {
        MeasuredLength(
          projectID: plan.projectID,
          roomID: plan.roomID,
          planID: planID,
          label: label,
          length: length,
          source: .plan,
          placement: .pageLine(from: line.start, to: line.end)
        )
      }
      .execute(db)
    }
  }

  package func renameMeasurement(_ id: MeasuredLength.ID, to label: String) throws {
    try database.write { db in
      try MeasuredLength.find(id).update { $0.label = label }.execute(db)
    }
  }

  package func deleteMeasurement(_ id: MeasuredLength.ID) throws {
    try database.write { db in
      try MeasuredLength.find(id).delete().execute(db)
    }
  }

  package func pin(_ stepID: Step.ID, at point: PagePoint) throws {
    try database.write { db in
      let existing =
        try PlanPin
        .where { $0.planID.eq(planID) && $0.stepID.eq(stepID) }
        .fetchOne(db)
      if var pin = existing {
        pin.x = point.x
        pin.y = point.y
        try PlanPin.update(pin).execute(db)
      } else {
        try PlanPin.insert { PlanPin(planID: planID, stepID: stepID, at: point) }.execute(db)
      }
    }
  }

  package func removePin(_ id: PlanPin.ID) throws {
    try database.write { db in
      try PlanPin.find(id).delete().execute(db)
    }
  }

  package func saveMarkup(_ data: Data) async throws {
    try await database.write { db in
      try PlanMarkup.upsert { PlanMarkup(planID: planID, data: data) }.execute(db)
    }
  }
}
