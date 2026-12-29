import Foundation
import ScribelineStore

package struct ProjectManifest: Codable, Equatable, Sendable {
  package struct File: Codable, Equatable, Sendable {
    package let id: StoredFile.ID
    package let name: String
    package let addedAt: Date
    package var path: String?
  }

  package struct Drawing: Codable, Equatable, Sendable {
    package let planID: Plan.ID
    package let path: String
  }

  package var format = 1
  package var lengthUnit = "0.1 mm"
  package var exportedAt: Date
  package var project: Project
  package var rooms: [Room]
  package var floorCoverings: [FloorCovering]
  package var steps: [Step]
  package var stepDependencies: [StepDependency]
  package var stepMeasurements: [StepMeasurement]
  package var measurements: [MeasuredLength]
  package var photos: [Photo]
  package var plans: [Plan]
  package var planPins: [PlanPin]
  package var planDrawings: [Drawing] = []
  package var models: [ModelAsset]
  package var parts: [Part]
  package var purchases: [Purchase]
  package var files: [File] = []

  init(of project: Project, at date: Date = Date(), in db: Database) throws {
    let id = project.id
    let stepIDs = Step.where { $0.projectID.eq(id) }.select(\.id)
    self.project = project
    exportedAt = date
    rooms = try Room.where { $0.projectID.eq(id) }.order { ($0.position, $0.id) }.fetchAll(db)
    floorCoverings = try FloorCovering
      .where { $0.roomID.in(Room.where { $0.projectID.eq(id) }.select(\.id)) }
      .order(by: \.roomID)
      .fetchAll(db)
    steps = try Step.where { $0.projectID.eq(id) }.order { ($0.position, $0.id) }.fetchAll(db)
    stepDependencies = try StepDependency.where { $0.stepID.in(stepIDs) }.order(by: \.id).fetchAll(db)
    stepMeasurements = try StepMeasurement.where { $0.stepID.in(stepIDs) }.order { ($0.position, $0.id) }.fetchAll(db)
    measurements = try MeasuredLength.where { $0.projectID.eq(id) }.order { ($0.measuredAt, $0.id) }.fetchAll(db)
    photos = try Photo.where { $0.projectID.eq(id) }.order { ($0.takenAt, $0.position, $0.id) }.fetchAll(db)
    plans = try Plan.where { $0.projectID.eq(id) }.order { ($0.createdAt, $0.pageIndex, $0.id) }.fetchAll(db)
    planPins = try PlanPin
      .where { $0.planID.in(Plan.where { $0.projectID.eq(id) }.select(\.id)) }
      .order(by: \.id)
      .fetchAll(db)
    models = try ModelAsset.where { $0.projectID.eq(id) }.order { ($0.addedAt, $0.id) }.fetchAll(db)
    parts = try Part.where { $0.projectID.eq(id) }.order(by: \.id).fetchAll(db)
    purchases = try Purchase.where { $0.projectID.eq(id) }.order(by: \.id).fetchAll(db)
  }

  package var missingFileCount: Int {
    var linked = Set(files.map(\.id))
    linked.formUnion(photos.flatMap { [$0.fileID, $0.depthFileID] }.compactMap(\.self))
    linked.formUnion(rooms.flatMap { [$0.scanFileID, $0.scanModelFileID] }.compactMap(\.self))
    linked.formUnion(plans.map(\.fileID))
    linked.formUnion(models.flatMap { $0.originalFileIDs + [$0.usdzFileID].compactMap(\.self) })
    linked.formUnion(purchases.compactMap(\.imageFileID))
    return linked.subtracting(files.filter { $0.path != nil }.map(\.id)).count
  }

  func encoded() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .custom { date, encoder in
      var container = encoder.singleValueContainer()
      try container.encode(date.addingTimeInterval(0.0005).formatted(timestamp))
    }
    return try encoder.encode(self)
  }
}

let timestamp = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
