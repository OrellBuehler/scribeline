import Foundation
import ScribelineStore

struct ProjectOverview: Equatable, Identifiable, Sendable {
  let project: Project
  let checklist: Checklist
  let currentMeasurement: MeasuredLength?
  let roomShape: RoomShape?
  let coverID: StoredFile.ID?

  var id: Project.ID { project.id }
  var status: ProjectStatus { checklist.status(of: project) }
}

extension [ProjectOverview] {
  var open: [ProjectOverview] { filter { $0.project.archivedAt == nil } }

  var archived: [ProjectOverview] {
    filter { $0.project.archivedAt != nil }
      .sorted { ($0.project.archivedAt ?? .distantPast) > ($1.project.archivedAt ?? .distantPast) }
  }
}

struct ProjectOverviews: FetchKeyRequest {
  func fetch(_ db: Database) throws -> [ProjectOverview] {
    let steps = Dictionary(
      grouping: try Step.order { ($0.position, $0.id) }.fetchAll(db),
      by: \.projectID
    )
    let dependencies = Dictionary(grouping: try StepDependency.fetchAll(db), by: \.stepID)
    let rooms = Dictionary(
      grouping: try Room.where { $0.shape.isNot(nil) }.order { ($0.position, $0.name) }.fetchAll(db),
      by: \.projectID
    )
    let results = Dictionary(
      grouping: try Photo.where(\.showsResult).order { ($0.takenAt.desc(), $0.id.desc()) }.fetchAll(db),
      by: \.projectID
    )
    let projects = try Project.order { $0.createdAt.desc() }.fetchAll(db)
    let overviews = try projects.map { project in
      let steps = steps[project.id] ?? []
      let checklist = Checklist(steps: steps, dependencies: steps.flatMap { dependencies[$0.id] ?? [] })
      let rooms = rooms[project.id] ?? []
      return ProjectOverview(
        project: project,
        checklist: checklist,
        currentMeasurement: try checklist.current.flatMap { try measurement(of: $0, in: db) },
        roomShape: (rooms.first { $0.id == checklist.current?.roomID } ?? rooms.first)?.shape,
        coverID: results[project.id]?.first?.fileID
      )
    }
    return [ProjectStatus.active, .planned, .done].flatMap { status in overviews.filter { $0.status == status } }
  }

  private func measurement(of step: Step, in db: Database) throws -> MeasuredLength? {
    let items = try StepMeasurement.where { $0.stepID.eq(step.id) }.fetchAll(db)
    guard items.count == 1, let id = items[0].measurementID else { return nil }
    let measurements = try MeasuredLength.where { $0.projectID.eq(step.projectID) }.fetchAll(db)
    return measurements.first { $0.id == id }?.newest(in: measurements)
  }
}
