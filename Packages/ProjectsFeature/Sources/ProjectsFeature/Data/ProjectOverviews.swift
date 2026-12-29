import Foundation
import ScribelineStore

struct ProjectOverview: Equatable, Identifiable, Sendable {
  let project: Project
  let checklist: Checklist
  let currentMeasurement: MeasuredLength?

  var id: Project.ID { project.id }
  var status: ProjectStatus { checklist.status(of: project) }
}

struct ProjectOverviews: FetchKeyRequest {
  func fetch(_ db: Database) throws -> [ProjectOverview] {
    let steps = Dictionary(
      grouping: try Step.order { ($0.position, $0.id) }.fetchAll(db),
      by: \.projectID
    )
    let dependencies = Dictionary(grouping: try StepDependency.fetchAll(db), by: \.stepID)
    let projects = try Project.order { $0.createdAt.desc() }.fetchAll(db)
    let overviews = try projects.map { project in
      let steps = steps[project.id] ?? []
      let checklist = Checklist(steps: steps, dependencies: steps.flatMap { dependencies[$0.id] ?? [] })
      return ProjectOverview(
        project: project,
        checklist: checklist,
        currentMeasurement: try checklist.current.flatMap { try measurement(of: $0, in: db) }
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
