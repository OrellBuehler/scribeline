import Foundation
import ScribelineStore

struct ProjectContents: FetchKeyRequest {
  let projectID: Project.ID

  struct Value: Sendable {
    var project: Project?
    var rooms: [Room] = []
    var checklist = Checklist()
    var stepMeasurements: [Step.ID: [StepMeasurement]] = [:]
    var measurements: [MeasuredLength.ID: MeasuredLength] = [:]
    var photos: [Step.ID: [Photo]] = [:]
    var otherPhotos: [Photo] = []

    var allPhotos: [Photo] { photos.values.joined() + otherPhotos }
    var resultPhotos: [Photo] {
      allPhotos.filter(\.showsResult)
        .sorted { ($0.takenAt, $0.id.uuidString) > ($1.takenAt, $1.id.uuidString) }
    }

    func room(of step: Step) -> Room? {
      rooms.first { $0.id == step.roomID }
    }

    func onlyMeasurement(of step: Step) -> StepMeasurement? {
      guard let items = stepMeasurements[step.id], items.count == 1 else { return nil }
      return items[0]
    }

    func measurement(for item: StepMeasurement) -> MeasuredLength? {
      item.measurementID.flatMap { measurements[$0] }?.newest(in: measurements.values)
    }
  }

  func fetch(_ db: Database) throws -> Value {
    guard let project = try Project.find(projectID).fetchOne(db) else { return Value() }
    let steps = try Step
      .where { $0.projectID.eq(projectID) }
      .order { ($0.position, $0.id) }
      .fetchAll(db)
    let stepIDs = steps.map(\.id)
    let knownStepIDs = Set(stepIDs)
    let photos = try Photo
      .where { $0.projectID.eq(projectID) }
      .order { ($0.position, $0.takenAt) }
      .fetchAll(db)

    return Value(
      project: project,
      rooms: try Room.where { $0.projectID.eq(projectID) }.order { ($0.position, $0.name) }.fetchAll(db),
      checklist: Checklist(
        steps: steps,
        dependencies: try StepDependency.where { $0.stepID.in(stepIDs) }.fetchAll(db)
      ),
      stepMeasurements: Dictionary(
        grouping: try StepMeasurement.where { $0.stepID.in(stepIDs) }.order { ($0.position, $0.id) }.fetchAll(db),
        by: \.stepID
      ),
      measurements: Dictionary(
        uniqueKeysWithValues: try MeasuredLength
          .where { $0.projectID.eq(projectID) }
          .fetchAll(db)
          .map { ($0.id, $0) }
      ),
      photos: Dictionary(grouping: photos.filter { $0.stepID.map(knownStepIDs.contains) ?? false }) { $0.stepID! },
      otherPhotos: photos.filter { !($0.stepID.map(knownStepIDs.contains) ?? false) }
    )
  }
}

extension MeasuredLength {
  func newest(in measurements: some Collection<MeasuredLength>) -> MeasuredLength {
    var newest = self
    var seen: Set = [id]
    while
      let next = measurements.filter({ $0.replacesID == newest.id }).max(by: { $0.measuredAt < $1.measuredAt }),
      seen.insert(next.id).inserted
    {
      newest = next
    }
    return newest
  }
}
