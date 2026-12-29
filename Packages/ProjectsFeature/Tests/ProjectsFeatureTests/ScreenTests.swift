import ScribelineStore
import SwiftUI
import Testing
import UIKit
@testable import ProjectsFeature

@MainActor
@Suite(.serialized)
struct ScreenTests {
  @Test func projects() async throws {
    try await render("projects") { _ in
      ProjectsView { _ in
        EmptyView()
      } roomPlan: { shape in
        Text("\(shape.walls.count) walls")
      }
    }
  }

  @Test func project() async throws {
    try await render("project") { _ in ProjectView(projectID: SampleData.floor.id) { _ in EmptyView() } }
  }

  @Test func steps() async throws {
    try await render("steps") { _ in StepsView(projectID: SampleData.floor.id) }
  }

  @Test func step() async throws {
    try await render("step") { _ in StepView(step: SampleData.steps[2]) }
  }

  @Test func stepWithWarning() async throws {
    try await render("step-warning") { database in
      let step = try database.write { db in
        let project = try Project.create(name: "Hall door", kind: .door, in: db)
        return try #require(try ProjectContents(projectID: project.id).fetch(db).checklist.current)
      }
      return StepView(step: step)
    }
  }

  @Test func newProject() async throws {
    try await render("new-project") { _ in NewProjectView { _ in } }
  }

  @Test func addStep() async throws {
    try await render("add-step") { database in
      let contents = try database.read { try ProjectContents(projectID: SampleData.floor.id).fetch($0) }
      return StepEditor(projectID: SampleData.floor.id, step: contents.checklist.steps[2], contents: contents)
    }
  }

  private func render(_ name: String, content: (any DatabaseWriter) throws -> some View) async throws {
    try await withDependencies {
      try $0.bootstrapSampleDatabase()
    } operation: {
      @Dependency(\.defaultDatabase) var database
      let root = try content(database)
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
      window.rootViewController = UIHostingController(rootView: NavigationStack { root })
      window.isHidden = false
      window.layoutIfNeeded()
      try await Task.sleep(for: .milliseconds(500))
      window.layoutIfNeeded()
      let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
      }
      guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { return }
      try image.pngData()?.write(to: URL(filePath: folder).appending(path: "\(name).png"))
    }
  }
}
