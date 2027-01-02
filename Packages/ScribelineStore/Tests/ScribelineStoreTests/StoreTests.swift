import Foundation
import ScribelineStore
import Testing

@testable import ScribelineStore

@Suite struct StoreTests {
  let database: any DatabaseWriter

  init() throws {
    database = try appDatabase()
    try database.write(SampleData.insert)
  }

  @Test func readsBackWhatWasStored() throws {
    try database.read { db throws in
      #expect(try Project.order(by: \.id).fetchAll(db) == [SampleData.floor, SampleData.wardrobe])
      #expect(try Room.fetchAll(db) == [SampleData.livingRoom])
      #expect(try Step.order(by: \.position).fetchAll(db) == SampleData.steps)
      #expect(try MeasuredLength.order(by: \.id).fetchAll(db) == SampleData.measurements)
      #expect(try StepMeasurement.order(by: \.position).fetchAll(db) == SampleData.stepMeasurements)
    }
  }

  @Test func storesTheArchiveDateAndResultPhotos() throws {
    let photos = [true, false].map { Photo(projectID: SampleData.floor.id, fileID: UUID(), showsResult: $0) }
    let date = Date(timeIntervalSince1970: 1_798_000_000)
    try database.write { db in
      try Project.find(SampleData.floor.id).update { $0.archivedAt = #bind(date) }.execute(db)
      try Photo.insert { photos }.execute(db)
      #expect(try Project.find(SampleData.floor.id).fetchOne(db)?.archivedAt == date)
      #expect(try Project.find(SampleData.wardrobe.id).fetchOne(db)?.archivedAt == nil)
      #expect(try Photo.where(\.showsResult).fetchAll(db).map(\.id) == [photos[0].id])
    }
  }

  @Test func storesEveryRecordType() throws {
    let projectID = SampleData.floor.id
    let plan = Plan(
      projectID: projectID, title: "Ground floor", fileID: UUID(), kind: .pdf, pageWidth: 595.5, pageHeight: 842,
      scale: ScaleReference(from: PagePoint(x: 1, y: 2), to: PagePoint(x: 3, y: 4), length: .meters(1)))
    let markup = PlanMarkup(planID: plan.id, data: Data([1, 2, 3]))
    let pin = PlanPin(planID: plan.id, stepID: SampleData.steps[0].id, at: PagePoint(x: 10.5, y: 20))
    let model = ModelAsset(
      projectID: projectID, name: "Chair", originalFileIDs: [UUID(), UUID()], width: .meters(0.5), height: .meters(1),
      depth: .meters(0.5), sourceUnit: .inches, upAxis: .z)
    let photo = Photo(projectID: projectID, stepID: SampleData.steps[0].id, fileID: UUID(), depthFileID: UUID())
    let part = Part(projectID: projectID, name: "Shelf", length: .meters(0.8), width: .meters(0.3), thickness: .millimeters(19))
    let purchase = Purchase(projectID: projectID, name: "Oak planks", quantity: 12.5, unit: "m²", priceInCents: 89_900, purchasedQuantity: 2.5,
      link: URL(string: "https://example.com/oak?size=1&room=a%20b"), barcode: "4006381333931", brand: "Oak Ltd",
      articleNumber: "123", details: "14 mm", currency: "CHF", imageFileID: UUID())
    let covering = FloorCovering(
      roomID: SampleData.livingRoom.id, boardLength: .meters(1.2), boardWidth: .millimeters(190), boardsPerPack: 8,
      purchaseID: purchase.id)
    try database.write { db in
      try Plan.insert { plan }.execute(db)
      try PlanMarkup.insert { markup }.execute(db)
      try PlanPin.insert { pin }.execute(db)
      try ModelAsset.insert { model }.execute(db)
      try Photo.insert { photo }.execute(db)
      try Part.insert { part }.execute(db)
      try Purchase.insert { purchase }.execute(db)
      try FloorCovering.insert { covering }.execute(db)

      #expect(try Plan.find(plan.id).fetchOne(db)?.scale == plan.scale)
      #expect(try PlanMarkup.find(plan.id).fetchOne(db) == markup)
      #expect(try PlanPin.find(pin.id).fetchOne(db) == pin)
      #expect(try ModelAsset.find(model.id).fetchOne(db)?.originalFileIDs == model.originalFileIDs)
      #expect(try Photo.find(photo.id).fetchOne(db)?.depthFileID == photo.depthFileID)
      #expect(try Part.find(part.id).fetchOne(db) == part)
      #expect(try Purchase.find(purchase.id).fetchOne(db) == purchase)
      #expect(try FloorCovering.find(covering.id).fetchOne(db) == covering)
      try Purchase.find(purchase.id).delete().execute(db)
      #expect(try FloorCovering.find(covering.id).fetchOne(db)?.purchaseID == nil)
    }
  }

  @Test func unknownValuesFromNewerVersionsStayReadable() throws {
    try database.write { db in
      try db.execute(sql: #"UPDATE "projects" SET "kind" = 'stairs', "status" = 'paused'"#)
      try db.execute(sql: #"UPDATE "measuredLengths" SET "source" = 'hologram', "measuringEdge" = 'side'"#)
      let project = try #require(try Project.find(SampleData.floor.id).fetchOne(db))
      #expect(project.kind == .other)
      #expect(project.status == .planned)
      let measurements = try MeasuredLength.fetchAll(db)
      #expect(measurements.allSatisfy { $0.status == .estimated && $0.measuringEdge == .unknown })
    }
  }

  @Test func filtersConfirmedMeasurements() throws {
    try database.read { db in
      let confirmed = try MeasuredLength.where { $0.source.in(MeasurementSource.confirmed) }.fetchAll(db)
      #expect(confirmed == [SampleData.measurements[0]])
    }
  }

  @Test func deletingProjectRemovesEverything() throws {
    try database.write { db in
      let file = try StoredFile.add(Data("photo".utf8), name: "photo.jpg", to: SampleData.floor.id, in: db)
      try Photo.insert { Photo(projectID: SampleData.floor.id, fileID: file.id) }.execute(db)
      try Project.find(SampleData.floor.id).delete().execute(db)
      #expect(try Project.fetchAll(db) == [SampleData.wardrobe])
      for table in ["rooms", "steps", "stepDependencies", "stepMeasurements", "measuredLengths", "photos", "storedFiles", "fileContents"] {
        #expect(try Int.fetchOne(db, sql: "SELECT count(*) FROM \(table)") == 0, "\(table)")
      }
    }
  }

  @Test func deletingRoomKeepsStepsAndMeasurements() throws {
    try database.write { db in
      let scan = try StoredFile.add(Data("scan".utf8), name: "room.json", to: SampleData.floor.id, in: db)
      let rescan = try StoredFile.add(Data("rescan".utf8), name: "room.json", to: SampleData.floor.id, in: db)
      try Room.find(SampleData.livingRoom.id).update { $0.scanFileID = #bind(scan.id) }.execute(db)
      try Room.find(SampleData.livingRoom.id).update { $0.scanFileID = #bind(rescan.id) }.execute(db)
      #expect(try StoredFile.select(\.id).fetchAll(db) == [rescan.id])
      try Room.find(SampleData.livingRoom.id).delete().execute(db)
      #expect(try Step.fetchAll(db).allSatisfy { $0.roomID == nil })
      #expect(try Step.fetchCount(db) == SampleData.steps.count)
      #expect(try MeasuredLength.fetchAll(db).allSatisfy { $0.roomID == nil })
      #expect(try StoredFile.fetchCount(db) == 0)
    }
  }

  @Test func deletingStepRemovesItsLinksAndPhotos() throws {
    try database.write { db in
      let file = try StoredFile.add(Data("photo".utf8), name: "photo.jpg", to: SampleData.floor.id, in: db)
      try Photo.insert { Photo(projectID: SampleData.floor.id, stepID: SampleData.steps[1].id, fileID: file.id) }.execute(db)
      try Step.find(SampleData.steps[1].id).delete().execute(db)
      #expect(try StepDependency.fetchAll(db) == [SampleData.dependencies[2]])
      #expect(try Photo.fetchCount(db) == 0)
      #expect(try StoredFile.fetchCount(db) == 0)
    }
  }

  @Test func deletingMeasurementKeepsTheRequirement() throws {
    try database.write { db in
      try MeasuredLength.find(SampleData.measurements[0].id).delete().execute(db)
      #expect(try StepMeasurement.fetchAll(db).allSatisfy { $0.measurementID == nil })
      #expect(try StepMeasurement.fetchCount(db) == 2)
    }
  }

  @Test func placementStaysWhileItsWallOrPageExists() throws {
    let projectID = SampleData.floor.id
    let roomID = SampleData.livingRoom.id
    let plan = Plan(projectID: projectID, title: "Page", fileID: UUID(), kind: .pdf, pageWidth: 1, pageHeight: 1)
    let photo = Photo(projectID: projectID, fileID: UUID())
    let line = MeasurementPlacement.pageLine(from: PagePoint(x: 0, y: 0), to: PagePoint(x: 1, y: 1))
    let wall = MeasurementPlacement.wallLength(SampleData.livingRoom.shape!.walls[0].id)
    let onWall = MeasuredLength(
      projectID: projectID, roomID: roomID, planID: plan.id, photoID: photo.id, length: .meters(1), source: .tape,
      placement: wall)
    let onPlan = MeasuredLength(
      projectID: projectID, roomID: roomID, planID: plan.id, length: .meters(1), source: .plan, placement: line)
    let onPhoto = MeasuredLength(
      projectID: projectID, roomID: roomID, photoID: photo.id, length: .meters(1), source: .tape, placement: line)

    func placements(afterDeleting delete: (Database) throws -> Void) throws -> [MeasurementPlacement?] {
      let database = try appDatabase()
      return try database.write { db in
        try SampleData.insert(in: db)
        try Plan.insert { plan }.execute(db)
        try Photo.insert { photo }.execute(db)
        try MeasuredLength.insert { [onWall, onPlan, onPhoto] }.execute(db)
        try delete(db)
        return try [onWall, onPlan, onPhoto].map { try #require(try MeasuredLength.find($0.id).fetchOne(db)).placement }
      }
    }
    #expect(try placements { try Room.find(roomID).delete().execute($0) } == [nil, line, line])
    #expect(try placements { try Plan.find(plan.id).delete().execute($0) } == [wall, nil, line])
    #expect(try placements { try Photo.find(photo.id).delete().execute($0) } == [wall, line, nil])
  }

  @Test func deletingPhotoRemovesTheLengthsReadFromIt() throws {
    let photo = Photo(projectID: SampleData.floor.id, fileID: UUID())
    let estimate = MeasuredLength(
      projectID: photo.projectID, photoID: photo.id, length: .meters(1), source: .lidarPhoto,
      placement: .pageLine(from: PagePoint(x: 0, y: 0), to: PagePoint(x: 1, y: 1)))
    let moved = MeasuredLength(projectID: photo.projectID, photoID: photo.id, length: .meters(1), source: .lidarPhoto)
    let tape = MeasuredLength(
      projectID: photo.projectID, photoID: photo.id, replacesID: estimate.id, length: .meters(1), source: .tape)
    try database.write { db in
      try Photo.insert { photo }.execute(db)
      try MeasuredLength.insert { [estimate, moved, tape] }.execute(db)
      try Photo.find(photo.id).delete().execute(db)
      #expect(try MeasuredLength.find(estimate.id).fetchOne(db) == nil)
      #expect(try #require(try MeasuredLength.find(moved.id).fetchOne(db)).photoID == nil)
      let kept = try #require(try MeasuredLength.find(tape.id).fetchOne(db))
      #expect(kept.photoID == nil)
      #expect(kept.replacesID == nil)
    }
  }

  @Test func replacedMeasurementStaysReplaced() throws {
    let first = SampleData.measurements[1]
    let second = MeasuredLength(projectID: first.projectID, replacesID: first.id, length: .meters(1), source: .laser)
    let third = MeasuredLength(projectID: first.projectID, replacesID: second.id, length: .meters(1), source: .tape)
    try database.write { db in
      try MeasuredLength.insert { [second, third] }.execute(db)
      try MeasuredLength.find(second.id).delete().execute(db)
      #expect(try MeasuredLength.find(third.id).fetchOne(db)?.replacesID == first.id)
    }
  }

  @Test func planFileStaysUntilItsLastPageIsDeleted() throws {
    try database.write { db in
      let file = try StoredFile.add(Data("pdf".utf8), name: "plan.pdf", to: SampleData.floor.id, in: db)
      let pages = (0..<2).map {
        Plan(projectID: SampleData.floor.id, title: "Page", fileID: file.id, kind: .pdf, pageIndex: $0, pageWidth: 1, pageHeight: 1)
      }
      try Plan.insert { pages }.execute(db)
      try Plan.find(pages[0].id).delete().execute(db)
      #expect(try StoredFile.fetchCount(db) == 1)
      try Plan.find(pages[1].id).delete().execute(db)
      #expect(try StoredFile.fetchCount(db) == 0)
    }
  }

  @Test func deletingModelRemovesItsFiles() throws {
    try database.write { db in
      let files = try ["chair.obj", "chair.mtl", "chair.usdz", "other.pdf"].map {
        try StoredFile.add(Data($0.utf8), name: $0, to: SampleData.floor.id, in: db)
      }
      let model = ModelAsset(
        projectID: SampleData.floor.id, name: "Chair", usdzFileID: files[2].id, originalFileIDs: files[0...1].map(\.id),
        width: .zero, height: .zero, depth: .zero)
      try ModelAsset.insert { model }.execute(db)
      try ModelAsset.find(model.id).delete().execute(db)
      #expect(try StoredFile.fetchAll(db).map(\.name) == ["other.pdf"])
    }
  }

  @Test func productPictureGoesWithItsPurchase() throws {
    try database.write { db in
      let pictures = try ["old.jpg", "new.jpg"].map {
        try StoredFile.add(Data($0.utf8), name: $0, to: SampleData.floor.id, in: db)
      }
      let purchase = Purchase(projectID: SampleData.floor.id, name: "Glue", imageFileID: pictures[0].id)
      try Purchase.insert { purchase }.execute(db)
      try Purchase.find(purchase.id).update { $0.imageFileID = #bind(pictures[1].id) }.execute(db)
      #expect(try StoredFile.fetchAll(db).map(\.id) == [pictures[1].id])
      try Purchase.find(purchase.id).delete().execute(db)
      #expect(try StoredFile.fetchCount(db) == 0)
    }
  }

  @Test func convertingAgainKeepsTheOriginal() throws {
    try database.write { db in
      let original = try StoredFile.add(Data("a".utf8), name: "chair.usdz", to: SampleData.floor.id, in: db)
      let converted = try StoredFile.add(Data("b".utf8), name: "chair-2.usdz", to: SampleData.floor.id, in: db)
      let model = ModelAsset(
        projectID: SampleData.floor.id, name: "Chair", usdzFileID: original.id, originalFileIDs: [original.id],
        width: .zero, height: .zero, depth: .zero)
      try ModelAsset.insert { model }.execute(db)
      try ModelAsset.find(model.id).update { $0.usdzFileID = #bind(converted.id) }.execute(db)
      #expect(try StoredFile.fetchCount(db) == 2)
      try ModelAsset.find(model.id).update { $0.usdzFileID = #bind(nil) }.execute(db)
      #expect(try StoredFile.fetchAll(db).map(\.id) == [original.id])
    }
  }

  @Test func filesComeBackAsURLs() async throws {
    let source = URL.temporaryDirectory.appending(path: "\(UUID()).txt")
    try Data("hello".utf8).write(to: source)
    let file = try await database.addFile(at: source, name: "note.txt", to: SampleData.floor.id)
    #expect(file.byteCount == 5)
    let url = try #require(try await database.fileURL(for: file.id))
    #expect(url.lastPathComponent == "note.txt")
    #expect(try String(contentsOf: url, encoding: .utf8) == "hello")
    try await database.write { db in try StoredFile.find(file.id).delete().execute(db) }
    try await database.removeCachedFilesWithoutRecord()
    #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    #expect(try await database.fileURL(for: file.id) == nil)
  }

  @Test func fileWithoutContentIsNotAvailableYet() async throws {
    let file = StoredFile(projectID: SampleData.floor.id, name: "photo.jpg", byteCount: 5)
    try await database.write { db in try StoredFile.insert { file }.execute(db) }
    #expect(try await database.fileURL(for: file.id) == nil)
  }

  @Test func copiesWithTheSameNameStayApart() async throws {
    let files = try await database.write { db in
      try ["one", "two"].map { try StoredFile.add(Data($0.utf8), name: "photo.jpg", to: SampleData.floor.id, in: db) }
    }
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    let urls = try #require(try await database.copyFiles(files.map(\.id), to: folder))
    #expect(try urls.map { try String(contentsOf: $0, encoding: .utf8) } == ["one", "two"])
    let second = try #require(try await database.copyFiles([files[1].id], to: folder))
    #expect(try String(contentsOf: second[0], encoding: .utf8) == "two")
  }

  @Test func namesCannotLeaveTheFolder() async throws {
    let files = try await database.write { db in
      try ["../../escape.txt", "textures/oak.png", "..", "../\u{301}accent.txt"].map {
        try StoredFile.add(Data(), name: $0, to: SampleData.floor.id, in: db)
      }
    }
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    let urls = try #require(try await database.copyFiles(files.map(\.id), to: folder))
    let start = folder.path(percentEncoded: false).unicodeScalars.count
    #expect(urls.map { String($0.path(percentEncoded: false).unicodeScalars.dropFirst(start)) }
      == ["escape.txt", "textures/oak.png", files[2].id.uuidString, "\u{301}accent.txt"])
  }

  #if canImport(CloudKit)
    @Test func schemaCanSync() throws {
      _ = try makeSyncEngine(for: database)
    }
  #endif
}
