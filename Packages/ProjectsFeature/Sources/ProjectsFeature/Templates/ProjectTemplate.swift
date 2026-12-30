import Foundation
import ScribelineCore

struct ProjectTemplate: Hashable, Sendable {
  let kind: ProjectKind
  let steps: [TemplateStep]

  static let all: [ProjectTemplate] = [.floor, .door, .wardrobe]

  static func template(for kind: ProjectKind) -> ProjectTemplate? {
    all.first { $0.kind == kind }
  }
}

struct TemplateStep: Hashable, Identifiable, Sendable {
  let id: String
  let title: String
  let instructions: String
  let warning: String?
  let measurements: [String]
  let requires: [String]

  init(
    _ id: String,
    _ title: String.LocalizationValue,
    _ instructions: String.LocalizationValue,
    warning: String.LocalizationValue? = nil,
    measurements: [String.LocalizationValue] = [],
    requires: [String] = []
  ) {
    self.id = id
    self.title = localized(title)
    self.instructions = localized(instructions)
    self.warning = warning.map { localized($0) }
    self.measurements = measurements.map { localized($0) }
    self.requires = requires
  }
}
