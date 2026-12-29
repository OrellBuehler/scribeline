import MeasurementInput
import ScribelineCore
import SQLiteData
import SwiftUI

struct ProjectMeasurements: DynamicProperty {
  @FetchAll var measurements: [MeasuredLength]
  @FetchAll var rooms: [Room]
  @FetchAll var plans: [Plan]
  @FetchAll var photos: [Photo]

  init(_ projectID: Project.ID) {
    _measurements = FetchAll(MeasuredLength.where { $0.projectID.eq(projectID) }.order { $0.measuredAt.desc() })
    _rooms = FetchAll(Room.where { $0.projectID.eq(projectID) }.order(by: \.position))
    _plans = FetchAll(Plan.where { $0.projectID.eq(projectID) }.order(by: \.title))
    _photos = FetchAll(Photo.where { $0.projectID.eq(projectID) }.order { $0.takenAt.desc() })
  }
}

extension MeasuredLength {
  func saveChanges(from original: MeasuredLength, in db: Database) throws {
    guard self != original else { return }
    try MeasuredLength.find(id).update { row in
      if label != original.label { row.label = label }
      if note != original.note { row.note = note }
      if roomID != original.roomID { row.roomID = roomID }
      if planID != original.planID { row.planID = planID }
      if photoID != original.photoID { row.photoID = photoID }
      if length != original.length { row.length = length }
      if source != original.source { row.source = source }
      if deviceName != original.deviceName { row.deviceName = deviceName }
      if measuringEdge != original.measuringEdge { row.measuringEdge = measuringEdge }
      if placement != original.placement { row.placement = #bind(placement) }
      if measuredAt != original.measuredAt { row.measuredAt = measuredAt }
    }
    .execute(db)
  }
}
