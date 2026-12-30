import Foundation
import ScribelineStore
import ZIPFoundation

package enum ImportError: Error {
  case notAProject, madeByNewerVersion, damaged, notEnoughSpace
}

package struct SharedProject: Sendable {
  package let manifest: ProjectManifest
  package let missingFileCount: Int
  package let byteCount: Int
  let url: URL

  @concurrent
  package static func open(_ url: URL) async throws -> SharedProject {
    try SharedProject(url)
  }

  init(_ url: URL) throws {
    let zip: Archive
    do { zip = try Archive(url: url, accessMode: .read) } catch { throw ImportError.notAProject }
    let entries = zip.filesByPath
    guard let entry = entries["project.json"], entry.uncompressedSize <= 20_000_000 else { throw ImportError.notAProject }
    var manifest = try ProjectManifest(shared: zip.contents(of: entry))
    var unused = entries.filter { $0.value.uncompressedSize <= 300_000_000 }
    manifest.forgetPaths { unused.removeValue(forKey: $0) == nil }
    missingFileCount = manifest.missingFileCount
    manifest.removeUnusable()
    self.manifest = manifest
    self.url = url
    byteCount = (manifest.files.compactMap(\.path) + manifest.planDrawings.map(\.path))
      .reduce(Int(entry.uncompressedSize)) { $0 + Int(entries[$1]?.uncompressedSize ?? 0) }
  }
}

extension DatabaseWriter {
  package func importProject(
    _ shared: SharedProject, progress: @escaping @Sendable (Double) -> Void = { _ in }
  ) async throws -> Project {
    let result: Result<Project, any Error>
    do {
      result = .success(try await write { try insert(shared, in: $0, progress: progress) })
    } catch let error as DatabaseError where error.resultCode == .SQLITE_CONSTRAINT {
      result = .failure(ImportError.damaged)
    } catch let error as DatabaseError where error.resultCode == .SQLITE_FULL {
      result = .failure(ImportError.notEnoughSpace)
    } catch {
      result = .failure(error)
    }
    try? await Task { try await writeWithoutTransaction { _ = try $0.checkpoint(.truncate) } }.value
    return try result.get()
  }
}

private func insert(_ shared: SharedProject, in db: Database, progress: (Double) -> Void) throws -> Project {
  let zip = try Archive(url: shared.url, accessMode: .read)
  let entries = zip.filesByPath
  var importedSize = Int(entries["project.json"]?.uncompressedSize ?? 0)
  func contents(at path: String) throws -> Data {
    guard let entry = entries[path] else { throw ImportError.damaged }
    let data = try zip.contents(of: entry)
    importedSize += data.count
    if shared.byteCount > 0 { progress(Double(importedSize) / Double(shared.byteCount)) }
    return data
  }

  let manifest = shared.manifest
  var project = manifest.project
  let names = Set(try Project.select(\.name).fetchAll(db))
  var number = 2
  while names.contains(project.name) {
    project.name = "\(manifest.project.name) \(number)"
    number += 1
  }

  try Project.insert { project }.execute(db)
  for file in manifest.files {
    guard let path = file.path else { continue }
    try StoredFile.add(contents(at: path), name: file.name, to: project.id, id: file.id, addedAt: file.addedAt, in: db)
  }
  for room in manifest.rooms { try Room.insert { room }.execute(db) }
  for step in manifest.steps { try Step.insert { step }.execute(db) }
  for dependency in manifest.stepDependencies { try StepDependency.insert { dependency }.execute(db) }
  for measurement in manifest.stepMeasurements { try StepMeasurement.insert { measurement }.execute(db) }
  for measurement in manifest.measurements { try MeasuredLength.insert { measurement }.execute(db) }
  for photo in manifest.photos { try Photo.insert { photo }.execute(db) }
  for plan in manifest.plans { try Plan.insert { plan }.execute(db) }
  for pin in manifest.planPins { try PlanPin.insert { pin }.execute(db) }
  for drawing in manifest.planDrawings {
    let data = try contents(at: drawing.path)
    try PlanMarkup.insert { PlanMarkup(planID: drawing.planID, data: data) }.execute(db)
  }
  for model in manifest.models { try ModelAsset.insert { model }.execute(db) }
  for part in manifest.parts { try Part.insert { part }.execute(db) }
  for purchase in manifest.purchases { try Purchase.insert { purchase }.execute(db) }
  for covering in manifest.floorCoverings { try FloorCovering.insert { covering }.execute(db) }

  _ = try ProjectManifest(of: project, in: db)
  return project
}

extension Archive {
  fileprivate var filesByPath: [String: Entry] {
    Dictionary(lazy.filter { $0.type == .file }.map { ($0.path, $0) }) { first, _ in first }
  }

  fileprivate func contents(of entry: Entry) throws -> Data {
    var data = Data(capacity: Int(entry.uncompressedSize))
    let checksum = try extract(entry) { chunk in
      data.append(chunk)
      guard data.count <= entry.uncompressedSize else { throw ImportError.damaged }
    }
    guard data.count == entry.uncompressedSize, checksum == entry.checksum else { throw ImportError.damaged }
    return data
  }
}
