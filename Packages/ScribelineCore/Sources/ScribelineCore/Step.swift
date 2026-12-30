import Foundation
import StructuredQueries

@Table
public struct Step: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var projectID: Project.ID
  public var roomID: Room.ID?
  public var position: Int
  public var title: String
  public var instructions: String
  public var notes: String
  public var warning: String?
  public var completedAt: Date?

  public init(
    id: UUID = UUID(),
    projectID: Project.ID,
    roomID: Room.ID? = nil,
    position: Int = 0,
    title: String,
    instructions: String = "",
    notes: String = "",
    warning: String? = nil,
    completedAt: Date? = nil
  ) {
    self.id = id
    self.projectID = projectID
    self.roomID = roomID
    self.position = position
    self.title = title
    self.instructions = instructions
    self.notes = notes
    self.warning = warning
    self.completedAt = completedAt
  }

  public var isDone: Bool { completedAt != nil }
}

@Table
public struct StepDependency: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var stepID: Step.ID
  public var requiredStepID: Step.ID

  public init(id: UUID = UUID(), stepID: Step.ID, requiredStepID: Step.ID) {
    self.id = id
    self.stepID = stepID
    self.requiredStepID = requiredStepID
  }
}

@Table
public struct StepMeasurement: Identifiable, Hashable, Codable, Sendable {
  public let id: UUID
  public var stepID: Step.ID
  public var measurementID: MeasuredLength.ID?
  public var label: String
  public var position: Int

  public init(
    id: UUID = UUID(),
    stepID: Step.ID,
    measurementID: MeasuredLength.ID? = nil,
    label: String,
    position: Int = 0
  ) {
    self.id = id
    self.stepID = stepID
    self.measurementID = measurementID
    self.label = label
    self.position = position
  }
}
