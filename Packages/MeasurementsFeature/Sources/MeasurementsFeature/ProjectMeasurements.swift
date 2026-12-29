import ScribelineStore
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
