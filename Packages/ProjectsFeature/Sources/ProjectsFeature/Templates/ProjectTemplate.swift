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
    _ title: String,
    _ instructions: String,
    warning: String? = nil,
    measurements: [String] = [],
    requires: [String] = []
  ) {
    self.id = id
    self.title = title
    self.instructions = instructions
    self.warning = warning
    self.measurements = measurements
    self.requires = requires
  }
}
