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
      } menu: { _ in
        EmptyView()
      } onCreate: { _ in
      }
    }
  }

  @Test func archive() async throws {
    try await render("archive") { database in
      try database.write { db in
        try Project.setArchived(Date(), id: SampleData.floor.id, in: db)
        try Photo.add([photo(.brown)], to: PhotoPlace(projectID: SampleData.floor.id, showsResult: true), in: db)
      }
      return ArchiveView()
    }
  }

  @Test func photos() async throws {
    try await render("photos") { database in
      try database.write { db in
        let project = SampleData.floor.id
        try Photo.add([photo(.brown), photo(.orange)], to: PhotoPlace(projectID: project, showsResult: true), in: db)
        try Photo.add([photo(.gray)], to: PhotoPlace(projectID: project), in: db)
        try Photo.add([photo(.darkGray)], to: PhotoPlace(SampleData.steps[0]), in: db)
      }
      return PhotosView(projectID: SampleData.floor.id)
    }
  }

  @Test func finishedProject() async throws {
    try await render("finished-project") { database in
      try database.write { db in
        for step in SampleData.steps { try Step.setCompleted(Date(), id: step.id, in: db) }
        try Photo.add([photo(.brown)], to: PhotoPlace(projectID: SampleData.floor.id, showsResult: true), in: db)
      }
      return ProjectView(projectID: SampleData.floor.id) { _ in EmptyView() } menuItems: { _ in EmptyView() }
    }
  }

  @Test func project() async throws {
    try await render("project") { _ in ProjectView(projectID: SampleData.floor.id) { _ in EmptyView() } menuItems: { _ in EmptyView() } }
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

  @Test func stepWithInstructions() async throws {
    try await render("step-instructions") { database in
      let step = try database.write { db in
        let project = try Project.create(name: "Bedroom floor", kind: .floor, roomName: "Bedroom", in: db)
        return try ProjectContents(projectID: project.id).fetch(db).checklist.steps[1]
      }
      return StepView(step: step)
    }
  }

  @Test func onlyArchivedProjects() async throws {
    try await render("only-archived") { database in
      try database.write { db in
        try Project.setArchived(Date(), id: SampleData.floor.id, in: db)
        try Project.setArchived(Date(), id: SampleData.wardrobe.id, in: db)
      }
      return ProjectsView { _ in EmptyView() } roomPlan: { _ in EmptyView() } menu: { _ in EmptyView() } onCreate: { _ in }
    }
  }

  @Test func editProject() async throws {
    try await render("edit-project") { _ in ProjectEditor(project: SampleData.floor) }
  }

  @Test func summary() throws {
    let database = try appDatabase()
    let contents = try database.write { db in
      let project = try Project.create(name: "Bedroom floor", kind: .floor, roomName: "Bedroom", in: db)
      let steps = try ProjectContents(projectID: project.id).fetch(db).checklist.steps
      for step in steps.prefix(6) { try Step.setCompleted(Date(), id: step.id, in: db) }
      try Step.setNotes("Batch 4711, 12 packs.\nOne pack was damaged and exchanged.", id: steps[2].id, in: db)
      let place = PhotoPlace(projectID: project.id, showsResult: true)
      try Photo.add([photo(.brown), photo(.orange), photo(.gray), photo(.darkGray)], to: place, in: db)
      try Photo.add([photo(.brown), photo(.orange)], to: PhotoPlace(steps[4]), in: db)
      return try ProjectContents(projectID: project.id).fetch(db)
    }
    let shapes = [CGSize(width: 400, height: 300), CGSize(width: 300, height: 400)]
    let images = contents.allPhotos.enumerated().map { index, photo in
      (photo.id, UIGraphicsImageRenderer(size: shapes[index % 2]).image { context in
        [UIColor.brown, .orange, .gray][index % 3].setFill()
        context.fill(CGRect(origin: .zero, size: shapes[index % 2]))
      })
    }
    let data = ProjectSummary.pdf(contents, images: Dictionary(uniqueKeysWithValues: images))
    #expect(data.starts(with: Data("%PDF".utf8)))
    guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { return }
    try data.write(to: URL(filePath: folder).appending(path: "summary.pdf"))
  }

  @Test func addStep() async throws {
    try await render("add-step") { database in
      let contents = try database.read { try ProjectContents(projectID: SampleData.floor.id).fetch($0) }
      return StepEditor(projectID: SampleData.floor.id, step: contents.checklist.steps[2], contents: contents)
    }
  }

  private func photo(_ color: UIColor) -> PreparedPhoto {
    let size = CGSize(width: 400, height: 300)
    let data = UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.8) { context in
      color.setFill()
      context.fill(CGRect(origin: .zero, size: size))
    }
    return PreparedPhoto(data: data, takenAt: Date())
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
      for variant in Variant.allCases {
        window.overrideUserInterfaceStyle = variant == .dark ? .dark : .light
        window.traitOverrides.preferredContentSizeCategory = variant == .largeText ? .accessibilityLarge : .large
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(500))
        window.layoutIfNeeded()
        var image = picture(of: window)
        for type in [UINavigationBar.self, UIControl.self] as [UIView.Type] where !isDrawn(image) {
          hide(type, in: window)
          image = picture(of: window)
        }
        #expect(isDrawn(image), "\(name) \(variant)")
        guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { continue }
        try image.pngData()?.write(to: URL(filePath: folder).appending(path: "\(name)-\(variant).png"))
      }
    }
  }

  private enum Variant: CaseIterable {
    case light, dark, largeText
  }

  private func picture(of window: UIWindow) -> UIImage {
    UIGraphicsImageRenderer(bounds: window.bounds).image { window.layer.render(in: $0.cgContext) }
  }

  private func hide(_ type: UIView.Type, in view: UIView) {
    for subview in view.subviews {
      if subview.isKind(of: type) { subview.isHidden = true } else { hide(type, in: subview) }
    }
  }

  private func isDrawn(_ image: UIImage) -> Bool {
    let size = CGSize(width: 40, height: 80)
    let small = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    guard let bytes = small.cgImage?.dataProvider?.data as Data? else { return false }
    return Set(bytes).count > 16
  }
}
