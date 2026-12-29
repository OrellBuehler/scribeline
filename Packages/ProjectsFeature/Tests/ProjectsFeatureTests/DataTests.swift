import Foundation
import ScribelineStore
import Testing
@testable import ProjectsFeature

struct DataTests {
  let database: any DatabaseWriter

  init() throws {
    database = try appDatabase()
  }

  private func create(_ kind: ProjectKind, room: String = "") throws -> Project {
    try database.write { try Project.create(name: "Test", kind: kind, roomName: room, in: $0) }
  }

  private func contents(_ project: Project) throws -> ProjectContents.Value {
    try database.read { try ProjectContents(projectID: project.id).fetch($0) }
  }

  @Test(arguments: ProjectTemplate.all)
  func createsEveryTemplateStep(template: ProjectTemplate) throws {
    let contents = try contents(try create(template.kind, room: "Hall"))
    #expect(contents.checklist.steps.map(\.title) == template.steps.map(\.title))
    #expect(contents.checklist.steps.map(\.warning) == template.steps.map(\.warning))
    #expect(contents.checklist.steps.allSatisfy { contents.room(of: $0)?.name == "Hall" })
    for (step, item) in zip(contents.checklist.steps, template.steps) {
      #expect(contents.checklist.required(for: step.id).count == item.requires.count)
      #expect((contents.stepMeasurements[step.id] ?? []).map(\.label) == item.measurements)
    }
  }

  @Test func otherProjectStartsEmpty() throws {
    let contents = try contents(try create(.other))
    #expect(contents.checklist.steps.isEmpty)
    #expect(contents.rooms.isEmpty)
    #expect(contents.project?.status == .planned)
  }

  @Test(arguments: ProjectTemplate.all)
  func canBeWorkedThroughToTheEnd(template: ProjectTemplate) throws {
    let project = try create(template.kind)
    for count in 1...template.steps.count {
      let current = try #require(try contents(project).checklist.current)
      #expect(try contents(project).checklist.missing(for: current.id).isEmpty)
      try database.write { try Step.setCompleted(Date(), id: current.id, in: $0) }
      #expect(try contents(project).checklist.completedCount == count)
      #expect(try contents(project).project?.status == (count < template.steps.count ? .active : .done))
    }
    #expect(try contents(project).checklist.current == nil)
  }

  @Test func reopeningAStepReopensTheProject() throws {
    let project = try create(.floor)
    let steps = try contents(project).checklist.steps
    try database.write { db in
      for step in steps { try Step.setCompleted(Date(), id: step.id, in: db) }
      try Step.setCompleted(nil, id: steps[3].id, in: db)
    }
    #expect(try contents(project).project?.status == .active)
    #expect(try contents(project).checklist.current?.id == steps[3].id)
  }

  @Test func deletingAStepFreesTheStepsThatWaitedForIt() throws {
    let project = try create(.floor)
    let steps = try contents(project).checklist.steps
    try database.write { try Step.delete(id: steps[0].id, in: $0) }
    let checklist = try contents(project).checklist
    #expect(checklist.steps.count == steps.count - 1)
    let strip = try #require(checklist.steps.first { $0.title == "Remove skirting and the old floor" })
    #expect(checklist.missing(for: strip.id).isEmpty)
    #expect(try database.read { try StepDependency.where { $0.requiredStepID.eq(steps[0].id) }.fetchCount($0) } == 0)
  }

  @Test func deletingAStepPassesItsRequirementsOn() throws {
    let project = try create(.floor)
    let steps = try contents(project).checklist.steps
    func step(_ title: String) throws -> Step { try #require(steps.first { $0.title == title }) }
    let level = try step("Level and clean the subfloor")
    let subfloor = try step("Check that the subfloor is flat, dry and firm")
    let underlay = try step("Lay the vapour barrier and underlay")
    let doors = try step("Shorten door frames and doors")
    try database.write { try Step.delete(id: level.id, in: $0) }
    let checklist = try contents(project).checklist
    #expect(checklist.required(for: underlay.id).map(\.id) == [subfloor.id])
    #expect(checklist.required(for: doors.id).contains(subfloor))
    #expect(checklist.required(for: doors.id).count == 2)
  }

  @Test func addingAStepReopensAFinishedProject() throws {
    let project = try create(.other)
    try database.write { db in
      let first = try Step.save(StepDraft(title: "First"), id: nil, projectID: project.id, in: db)
      try Step.setCompleted(Date(), id: first, in: db)
    }
    #expect(try contents(project).project?.status == .done)
    let second = try database.write {
      try Step.save(StepDraft(title: "Second"), id: nil, projectID: project.id, in: $0)
    }
    #expect(try contents(project).project?.status == .active)
    try database.write { try Step.delete(id: second, in: $0) }
    #expect(try contents(project).project?.status == .done)
  }

  @Test func deletingAStepDeletesItsPhotos() throws {
    let project = try create(.floor)
    let step = try contents(project).checklist.steps[0]
    let images = [Data([1]), Data([2])].map { PreparedPhoto(data: $0, takenAt: Date()) }
    try database.write { try Photo.add(images, to: PhotoPlace(step), in: $0) }
    #expect(try contents(project).photos[step.id]?.map(\.position) == [0, 1])
    #expect(try database.read { try StoredFile.fetchCount($0) } == 2)
    try database.write { try Step.delete(id: step.id, in: $0) }
    #expect(try contents(project).photos.isEmpty)
    #expect(try database.read { try StoredFile.fetchCount($0) } == 0)
  }

  @Test func galleryPhotosBelongToTheProject() throws {
    let project = try create(.floor)
    let step = try contents(project).checklist.steps[0]
    func image(_ day: Double) -> PreparedPhoto {
      PreparedPhoto(data: Data([1]), takenAt: Date(timeIntervalSince1970: day * 86_400))
    }
    try database.write { db in
      try Photo.add([image(1), image(2)], to: PhotoPlace(projectID: project.id), in: db)
      try Photo.add([image(3)], to: PhotoPlace(projectID: project.id, showsResult: true), in: db)
      try Photo.add([image(4)], to: PhotoPlace(step), in: db)
    }
    var saved = try contents(project)
    #expect(saved.otherPhotos.map(\.position) == [0, 1, 2])
    #expect(saved.photos[step.id]?.map(\.position) == [0])
    #expect(saved.allPhotos.count == 4)
    #expect(saved.resultPhotos.map(\.id) == [saved.otherPhotos[2].id])

    let stepPhoto = try #require(saved.photos[step.id]?.first)
    try database.write { try Photo.setShowsResult(true, id: stepPhoto.id, in: $0) }
    saved = try contents(project)
    #expect(saved.resultPhotos.map(\.id) == [stepPhoto.id, saved.otherPhotos[2].id])
    #expect(try database.read { try ProjectOverviews().fetch($0) }.first?.coverID == stepPhoto.fileID)

    try database.write { try Photo.setShowsResult(false, id: stepPhoto.id, in: $0) }
    saved = try contents(project)
    #expect(saved.resultPhotos.map(\.id) == [saved.otherPhotos[2].id])
  }

  @Test func archivingHidesAProjectAndKeepsItsStatus() throws {
    let project = try create(.floor)
    let other = try create(.door)
    let steps = try contents(project).checklist.steps
    func overviews() throws -> [ProjectOverview] { try database.read { try ProjectOverviews().fetch($0) } }
    try database.write { db in
      for step in steps { try Step.setCompleted(Date(), id: step.id, in: db) }
      try Project.setArchived(Date(), id: project.id, in: db)
    }
    #expect(try overviews().open.map(\.id) == [other.id])
    #expect(try overviews().archived.map(\.id) == [project.id])
    #expect(try contents(project).project?.status == .done)

    try database.write { try Project.setArchived(nil, id: project.id, in: $0) }
    #expect(try overviews().archived.isEmpty)
    #expect(try contents(project).project?.status == .done)
  }

  @Test(arguments: [ProjectStatus.planned, .active, .done])
  func workingOnStepsBringsAProjectBackFromTheArchive(status: ProjectStatus) throws {
    let project = try create(.floor)
    let steps = try contents(project).checklist.steps
    try database.write { db in
      let finished = switch status {
      case .planned: 0
      case .active: 3
      case .done: steps.count
      }
      for step in steps.prefix(finished) { try Step.setCompleted(Date(), id: step.id, in: db) }
    }
    func comesBack(after change: (Database) throws -> Void) throws -> Bool {
      try database.write { db in
        try Project.setArchived(Date(), id: project.id, in: db)
        try change(db)
        return try Project.find(project.id).fetchOne(db)?.archivedAt == nil
      }
    }
    #expect(try !comesBack { try Step.setNotes("Pack left in the cellar", id: steps[0].id, in: $0) })
    #expect(try comesBack { try Step.setCompleted(nil, id: steps[0].id, in: $0) })
    #expect(try comesBack { try Step.setCompleted(Date(), id: steps[0].id, in: $0) })
    #expect(try comesBack { _ = try Step.save(StepDraft(title: "Paint"), id: nil, projectID: project.id, in: $0) })
  }

  @Test func deletingARoomKeepsItsSteps() throws {
    let project = try create(.floor, room: "Hall")
    let room = try #require(try contents(project).rooms.first)
    try database.write { try Room.find(room.id).delete().execute($0) }
    let steps = try contents(project).checklist.steps
    #expect(steps.count == 15)
    #expect(steps.allSatisfy { $0.roomID == nil })
  }

  @Test func reorderingKeepsRequirements() throws {
    let project = try create(.door)
    let steps = try contents(project).checklist.steps
    try database.write { try Step.reorder(steps.map(\.id).reversed(), in: $0) }
    let checklist = try contents(project).checklist
    #expect(checklist.steps.map(\.id) == steps.map(\.id).reversed())
    #expect(checklist.current?.id == steps[0].id)
  }

  @Test func savingADraftAddsAndChangesAStep() throws {
    let project = try create(.floor)
    let steps = try contents(project).checklist.steps
    var draft = StepDraft(title: "Order a skip", requiredStepIDs: [steps[0].id, steps[1].id])
    draft.measurements = [.init(label: "Volume"), .init(label: "")]
    let id = try database.write { try Step.save(draft, id: nil, projectID: project.id, in: $0) }

    var saved = try contents(project)
    #expect(saved.checklist.steps.last?.id == id)
    #expect(Set(saved.checklist.required(for: id).map(\.id)) == draft.requiredStepIDs)
    let first = try #require(saved.stepMeasurements[id]?.first)
    #expect(saved.stepMeasurements[id]?.count == 1)

    draft.title = "Book a skip"
    draft.requiredStepIDs = [steps[1].id, steps[2].id]
    draft.measurements = [.init(label: "Height"), .init(id: first.id, label: "Width")]
    _ = try database.write { try Step.save(draft, id: id, projectID: project.id, in: $0) }
    saved = try contents(project)
    #expect(saved.checklist.steps.last?.title == "Book a skip")
    #expect(Set(saved.checklist.required(for: id).map(\.id)) == draft.requiredStepIDs)
    #expect(saved.stepMeasurements[id]?.map(\.label) == ["Height", "Width"])
    #expect(saved.stepMeasurements[id]?.last?.id == first.id)
  }

  @Test func requirementsCannotFormACircle() throws {
    let checklist = try contents(try create(.floor)).checklist
    let first = checklist.steps[0], last = checklist.steps[14]
    #expect(!checklist.canRequire(last.id, for: first.id))
    #expect(!checklist.canRequire(first.id, for: first.id))
    #expect(checklist.canRequire(first.id, for: last.id))
  }

  @Test func showsTheNewestMeasurement() throws {
    let project = try create(.floor)
    let scanned = MeasuredLength(projectID: project.id, length: .meters(2.45), source: .scan)
    let taped = MeasuredLength(projectID: project.id, replacesID: scanned.id, length: .meters(2.413), source: .tape)
    let item = StepMeasurement(stepID: UUID(), measurementID: scanned.id, label: "Width")
    try database.write { db in
      try MeasuredLength.insert { scanned }.execute(db)
      #expect(try ProjectContents(projectID: project.id).fetch(db).measurement(for: item)?.id == scanned.id)
      try MeasuredLength.insert { taped }.execute(db)
    }
    #expect(try contents(project).measurement(for: item)?.id == taped.id)
  }

  @Test func overviewsStartWithTheProjectInProgress() throws {
    let old = try database.write { try Project.create(name: "Old", kind: .door, now: .distantPast, in: $0) }
    let new = try create(.floor)
    var overviews = try database.read { try ProjectOverviews().fetch($0) }
    #expect(overviews.map(\.id) == [new.id, old.id])
    #expect(overviews[0].checklist == (try contents(new)).checklist)

    let step = try #require(overviews[1].checklist.current)
    try database.write { try Step.setCompleted(Date(), id: step.id, in: $0) }
    overviews = try database.read { try ProjectOverviews().fetch($0) }
    #expect(overviews.map(\.id) == [old.id, new.id])
  }

  @Test func overviewsIgnoreAnOutdatedStatus() throws {
    let finished = try create(.floor)
    let planned = try database.write { try Project.create(name: "Old", kind: .door, now: .distantPast, in: $0) }
    try database.write { db in
      try Project.find(finished.id).update { $0.status = #bind(.active) }.execute(db)
      try Step.where { $0.projectID.eq(finished.id) }.update { $0.completedAt = #bind(Date()) }.execute(db)
    }
    let overviews = try database.read { try ProjectOverviews().fetch($0) }
    #expect(overviews.map(\.id) == [planned.id, finished.id])
    #expect(overviews.map(\.status) == [.planned, .done])
  }

  @Test func photosOfAnUnknownStepStayVisible() throws {
    let project = try create(.floor)
    let photo = Photo(projectID: project.id, stepID: UUID(), fileID: UUID())
    try database.write { try Photo.insert { photo }.execute($0) }
    #expect(try contents(project).otherPhotos.map(\.id) == [photo.id])
    #expect(try contents(project).photos.isEmpty)
  }

  @Test func overviewShowsTheRoomOfTheCurrentStep() throws {
    let project = try create(.other)
    let shapes: [RoomShape?] = [
      nil,
      .rectangle(width: .meters(4), depth: .meters(3), height: .meters(2.4)),
      .rectangle(width: .meters(2), depth: .meters(3), height: .meters(2.4)),
    ]
    let rooms = shapes.enumerated().map { Room(projectID: project.id, name: "Room", position: $0, shape: $1) }
    try database.write { try Room.insert { rooms }.execute($0) }
    func shown() throws -> RoomShape? { try database.read { try ProjectOverviews().fetch($0) }.first?.roomShape }
    #expect(try shown() == shapes[1])

    let step = Step(projectID: project.id, roomID: rooms[2].id, title: "Paint")
    try database.write { try Step.insert { step }.execute($0) }
    #expect(try shown() == shapes[2])
    try database.write { try Step.find(step.id).update { $0.roomID = #bind(rooms[0].id) }.execute($0) }
    #expect(try shown() == shapes[1])
  }

  @Test func overviewShowsTheOnlyMeasurementOfTheCurrentStep() throws {
    let project = try create(.other)
    let step = Step(projectID: project.id, title: "Cut the last row")
    let width = MeasuredLength(projectID: project.id, length: .millimeters(164), source: .tape)
    try database.write { db in
      try Step.insert { step }.execute(db)
      try MeasuredLength.insert { width }.execute(db)
      try StepMeasurement.insert { StepMeasurement(stepID: step.id, measurementID: width.id, label: "Width") }.execute(db)
    }
    #expect(try database.read { try ProjectOverviews().fetch($0) }.first?.currentMeasurement?.id == width.id)
  }
}
