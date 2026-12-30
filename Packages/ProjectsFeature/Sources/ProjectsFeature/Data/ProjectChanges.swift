import Foundation
import ScribelineStore

struct StepDraft: Equatable, Sendable {
  var title = ""
  var instructions = ""
  var roomID: Room.ID?
  var requiredStepIDs: Set<Step.ID> = []
  var measurements: [MeasurementLabel] = []

  struct MeasurementLabel: Equatable, Identifiable, Sendable {
    var id = UUID()
    var label = ""
  }
}

extension StepDraft {
  init(_ step: Step, contents: ProjectContents.Value) {
    title = step.title
    instructions = step.instructions
    roomID = step.roomID
    requiredStepIDs = Set(contents.checklist.required(for: step.id).map(\.id))
    measurements = (contents.stepMeasurements[step.id] ?? []).map { .init(id: $0.id, label: $0.label) }
  }
}

extension Project {
  static func create(
    name: String,
    kind: ProjectKind,
    roomName: String = "",
    now: Date = Date(),
    in db: Database
  ) throws -> Project {
    let project = Project(name: name, kind: kind, createdAt: now)
    try Project.insert { project }.execute(db)

    var room: Room?
    if !roomName.isEmpty {
      let new = Room(projectID: project.id, name: roomName)
      try Room.insert { new }.execute(db)
      room = new
    }

    var ids: [String: Step.ID] = [:]
    for (position, item) in (ProjectTemplate.template(for: kind)?.steps ?? []).enumerated() {
      let step = Step(
        projectID: project.id,
        roomID: room?.id,
        position: position,
        title: item.title,
        instructions: item.instructions,
        warning: item.warning
      )
      ids[item.id] = step.id
      try Step.insert { step }.execute(db)
      for requiredID in item.requires.compactMap({ ids[$0] }) {
        try StepDependency.insert { StepDependency(stepID: step.id, requiredStepID: requiredID) }.execute(db)
      }
      for (position, label) in item.measurements.enumerated() {
        try StepMeasurement.insert { StepMeasurement(stepID: step.id, label: label, position: position) }.execute(db)
      }
    }
    return project
  }

  static func updateStatus(of id: Project.ID, in db: Database) throws {
    guard let project = try Project.find(id).fetchOne(db) else { return }
    let checklist = Checklist(steps: try Step.where { $0.projectID.eq(id) }.fetchAll(db))
    let status = checklist.status(of: project)
    if status != project.status {
      try Project.find(id).update { $0.status = #bind(status) }.execute(db)
    }
  }

  static func setArchived(_ date: Date?, id: Project.ID, in db: Database) throws {
    try updateStatus(of: id, in: db)
    try Project.find(id).update { $0.archivedAt = #bind(date) }.execute(db)
  }

  static func bringBack(_ id: Project.ID, in db: Database) throws {
    try Project.where { $0.id.eq(id) && $0.archivedAt.isNot(nil) }
      .update { $0.archivedAt = #bind(nil) }
      .execute(db)
  }
}

extension Step {
  static func setCompleted(_ date: Date?, id: Step.ID, in db: Database) throws {
    guard let step = try Step.find(id).fetchOne(db) else { return }
    try Step.find(id).update { $0.completedAt = #bind(date) }.execute(db)
    try Project.bringBack(step.projectID, in: db)
    try Project.updateStatus(of: step.projectID, in: db)
  }

  static func setNotes(_ notes: String, id: Step.ID, in db: Database) throws {
    try Step.find(id).update { $0.notes = notes }.execute(db)
  }

  static func reorder(_ ids: [Step.ID], in db: Database) throws {
    for (position, id) in ids.enumerated() {
      try Step.find(id).update { $0.position = position }.execute(db)
    }
  }

  static func delete(id: Step.ID, in db: Database) throws {
    guard let step = try Step.find(id).fetchOne(db) else { return }
    let required = try StepDependency.where { $0.stepID.eq(id) }.fetchAll(db).map(\.requiredStepID)
    for waiting in try StepDependency.where({ $0.requiredStepID.eq(id) }).fetchAll(db) {
      let existing = try StepDependency.where { $0.stepID.eq(waiting.stepID) }.fetchAll(db).map(\.requiredStepID)
      for requiredID in Set(required).subtracting(existing) {
        try StepDependency.insert { StepDependency(stepID: waiting.stepID, requiredStepID: requiredID) }.execute(db)
      }
    }
    try Step.find(id).delete().execute(db)
    try Project.updateStatus(of: step.projectID, in: db)
  }

  static func save(_ draft: StepDraft, id: Step.ID?, projectID: Project.ID, in db: Database) throws -> Step.ID {
    let stepID: Step.ID
    if let id {
      stepID = id
      try Step.find(id).update {
        $0.title = draft.title
        $0.instructions = draft.instructions
        $0.roomID = #bind(draft.roomID)
      }
      .execute(db)
    } else {
      let last = try Step.where { $0.projectID.eq(projectID) }.fetchAll(db).map(\.position).max()
      let step = Step(
        projectID: projectID,
        roomID: draft.roomID,
        position: (last ?? -1) + 1,
        title: draft.title,
        instructions: draft.instructions
      )
      stepID = step.id
      try Step.insert { step }.execute(db)
      try Project.bringBack(projectID, in: db)
    }

    let dependencies = try StepDependency.where { $0.stepID.eq(stepID) }.fetchAll(db)
    for dependency in dependencies where !draft.requiredStepIDs.contains(dependency.requiredStepID) {
      try StepDependency.find(dependency.id).delete().execute(db)
    }
    for requiredID in draft.requiredStepIDs.subtracting(dependencies.map(\.requiredStepID)) {
      try StepDependency.insert { StepDependency(stepID: stepID, requiredStepID: requiredID) }.execute(db)
    }

    let measurements = try StepMeasurement.where { $0.stepID.eq(stepID) }.fetchAll(db)
    let labels = draft.measurements.filter { !$0.label.isEmpty }
    for measurement in measurements where !labels.contains(where: { $0.id == measurement.id }) {
      try StepMeasurement.find(measurement.id).delete().execute(db)
    }
    for (position, item) in labels.enumerated() {
      if measurements.contains(where: { $0.id == item.id }) {
        try StepMeasurement.find(item.id).update {
          $0.label = item.label
          $0.position = position
        }
        .execute(db)
      } else {
        try StepMeasurement.insert {
          StepMeasurement(id: item.id, stepID: stepID, label: item.label, position: position)
        }
        .execute(db)
      }
    }

    try Project.updateStatus(of: projectID, in: db)
    return stepID
  }
}

extension Room {
  static func add(name: String, projectID: Project.ID, in db: Database) throws {
    let last = try Room.where { $0.projectID.eq(projectID) }.fetchAll(db).map(\.position).max()
    try Room.insert { Room(projectID: projectID, name: name, position: (last ?? -1) + 1) }.execute(db)
  }
}

struct PhotoPlace: Equatable, Sendable {
  let projectID: Project.ID
  var roomID: Room.ID?
  var stepID: Step.ID?
  var showsResult = false
}

extension PhotoPlace {
  init(_ step: Step) {
    self.init(projectID: step.projectID, roomID: step.roomID, stepID: step.id)
  }
}

extension Photo {
  static func add(_ images: [PreparedPhoto], to place: PhotoPlace, in db: Database) throws {
    let last = try Photo.where { $0.projectID.eq(place.projectID) }.fetchAll(db)
      .filter { $0.stepID == place.stepID }
      .map(\.position).max()
    for (offset, image) in images.enumerated() {
      let file = try StoredFile.add(image.data, name: image.name, to: place.projectID, in: db)
      try Photo.insert {
        Photo(
          projectID: place.projectID,
          roomID: place.roomID,
          stepID: place.stepID,
          fileID: file.id,
          position: (last ?? -1) + 1 + offset,
          takenAt: image.takenAt,
          showsResult: place.showsResult
        )
      }
      .execute(db)
    }
  }

  static func setShowsResult(_ showsResult: Bool, id: Photo.ID, in db: Database) throws {
    try Photo.find(id).update { $0.showsResult = showsResult }.execute(db)
  }
}

struct PreparedPhoto: Sendable {
  let data: Data
  let takenAt: Date

  var name: String { localized("Photo \(takenAt.formatted(.iso8601.year().month().day()))") + ".jpg" }
}
