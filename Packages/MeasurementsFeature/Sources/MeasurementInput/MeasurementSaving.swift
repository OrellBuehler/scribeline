import Foundation
import ScribelineStore

public struct NewPhoto: Equatable, Sendable {
  public let data: Data
  public let name: String

  public init(data: Data, name: String) {
    self.data = data
    self.name = name
  }
}

extension MeasurementDraft {
  public func save(
    at date: Date,
    with newPhoto: NewPhoto? = nil,
    for itemID: StepMeasurement.ID? = nil,
    in db: Database
  ) throws {
    guard var measurement = measurement(at: date) else { return }
    if let newPhoto {
      let file = try StoredFile.add(newPhoto.data, name: newPhoto.name, to: projectID, in: db)
      let photo = Photo(
        projectID: projectID,
        roomID: roomID,
        fileID: file.id,
        caption: measurement.label,
        takenAt: date
      )
      try Photo.insert { photo }.execute(db)
      measurement.photoID = photo.id
      if case .pageLine = measurement.placement, base.planID == nil { measurement.placement = nil }
    }
    if let original {
      try measurement.saveChanges(from: original, in: db)
    } else {
      try MeasuredLength.insert { measurement }.execute(db)
    }
    if let itemID {
      try StepMeasurement.find(itemID).update { $0.measurementID = #bind(measurement.id) }.execute(db)
    }
  }
}

extension MeasuredLength {
  func saveChanges(from original: MeasuredLength, in db: Database) throws {
    guard self != original else { return }
    try MeasuredLength.find(id).update { row in
      if label != original.label { row.label = #bind(label) }
      if note != original.note { row.note = #bind(note) }
      if roomID != original.roomID { row.roomID = #bind(roomID) }
      if planID != original.planID { row.planID = #bind(planID) }
      if photoID != original.photoID { row.photoID = #bind(photoID) }
      if length != original.length { row.length = #bind(length) }
      if source != original.source { row.source = #bind(source) }
      if deviceName != original.deviceName { row.deviceName = #bind(deviceName) }
      if measuringEdge != original.measuringEdge { row.measuringEdge = #bind(measuringEdge) }
      if placement != original.placement { row.placement = #bind(placement) }
      if measuredAt != original.measuredAt { row.measuredAt = #bind(measuredAt) }
    }
    .execute(db)
  }
}
