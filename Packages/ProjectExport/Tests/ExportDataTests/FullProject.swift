import Foundation
import ScribelineStore

struct FullProject {
  let project = SampleData.floor
  let missingFile = StoredFile(projectID: SampleData.floor.id, name: "On its way.pdf", byteCount: 9)
  private(set) var contents: [StoredFile.ID: Data] = [:]
  private(set) var paths: [StoredFile.ID: String] = [:]
  let drawing = Data("drawing".utf8)

  init(in db: Database) throws {
    try SampleData.insert(in: db)
    let room = SampleData.livingRoom
    let step = SampleData.steps[1]
    let noon = Date(timeIntervalSince1970: 1_798_027_200)

    let scan = try add("Room scan.json", at: "scans/Living room/Room scan.json", in: db)
    let scanModel = try add("Room scan.usdz", at: "scans/Living room/Room scan.usdz", in: db)
    try Room.find(room.id).update {
      $0.scanFileID = #bind(scan)
      $0.scanModelFileID = #bind(scanModel)
      $0.scannedAt = #bind(noon)
    }
    .execute(db)

    let stepPhoto = try add("Photo.jpg", at: "photos/2026-12-23 Lay the underlay.jpg", in: db)
    let depth = try add("Photo depth.plist", at: "photos/depth/2026-12-23 Window wall.plist", in: db)
    let measuredPhoto = try add("Photo.jpg", at: "photos/2026-12-23 Window wall.jpg", in: db)
    let finished = try add("Photo.jpg", at: "photos/finished/2026-12-23 Living room.jpg", in: db)
    try Photo.insert {
      Photo(projectID: project.id, roomID: room.id, stepID: step.id, fileID: stepPhoto, takenAt: noon)
      Photo(
        projectID: project.id, roomID: room.id, fileID: measuredPhoto, depthFileID: depth, caption: "Window wall",
        takenAt: noon)
      Photo(projectID: project.id, roomID: room.id, fileID: finished, takenAt: noon, showsResult: true)
    }
    .execute(db)

    let pdf = try add("Grundriss Küche.pdf", at: "plans/Grundriss Küche.pdf", in: db)
    let plans = ["Ground floor", "Upper floor"].enumerated().map { index, title in
      Plan(
        projectID: project.id, title: title, fileID: pdf, kind: .pdf, pageIndex: index, pageWidth: 595.5,
        pageHeight: 842, createdAt: noon)
    }
    try Plan.insert { plans }.execute(db)
    try PlanMarkup.insert { PlanMarkup(planID: plans[1].id, data: drawing) }.execute(db)
    try PlanPin.insert { PlanPin(planID: plans[0].id, stepID: step.id, at: PagePoint(x: 10.5, y: 20)) }.execute(db)

    let originals = [
      try add("chair.obj", at: "models/Chair/chair.obj", in: db),
      try add("textures/oak.png", at: "models/Chair/textures/oak.png", in: db),
    ]
    let usdz = try add("chair.usdz", at: "models/Chair/chair.usdz", in: db)
    try ModelAsset.insert {
      ModelAsset(
        projectID: project.id, name: "Chair", usdzFileID: usdz, originalFileIDs: originals, width: .meters(0.5),
        height: .meters(1), depth: .meters(0.5), addedAt: noon)
    }
    .execute(db)

    _ = try add("Offer.txt", at: "files/Offer.txt", in: db)
    try StoredFile.insert { missingFile }.execute(db)

    let picture = try add("product.jpg", at: "purchases/Oak planks.jpg", in: db)
    let purchase = Purchase(
      projectID: project.id, name: "Oak planks", quantity: 9, unit: "packs", priceInCents: 4990, imageFileID: picture)
    try Purchase.insert { purchase }.execute(db)
    try Part.insert {
      Part(projectID: project.id, name: "Threshold", length: .millimeters(885), width: .millimeters(40), thickness: .millimeters(8))
    }
    .execute(db)
    try FloorCovering.insert {
      FloorCovering(
        roomID: room.id, name: "Oak", boardLength: .meters(2.2), boardWidth: .millimeters(180), boardsPerPack: 6,
        purchaseID: purchase.id)
    }
    .execute(db)

    let other = try StoredFile.add(Data("other".utf8), name: "Other.pdf", to: SampleData.wardrobe.id, in: db)
    try Plan.insert {
      Plan(projectID: SampleData.wardrobe.id, title: "Other", fileID: other.id, kind: .pdf, pageWidth: 1, pageHeight: 1)
    }
    .execute(db)
    try Step.insert { Step(projectID: SampleData.wardrobe.id, title: "Other") }.execute(db)
  }

  private mutating func add(_ name: String, at path: String, in db: Database) throws -> StoredFile.ID {
    let data = Data(path.utf8)
    let file = try StoredFile.add(data, name: name, to: project.id, in: db)
    contents[file.id] = data
    paths[file.id] = path
    return file.id
  }
}
