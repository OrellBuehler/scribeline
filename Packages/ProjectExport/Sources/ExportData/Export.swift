import Foundation
import ScribelineStore
import ZIPFoundation

package struct ExportedProject: Equatable, Sendable {
  package let url: URL
  package let byteCount: Int
  package let manifest: ProjectManifest
}

extension DatabaseReader {
  package func exportProject(
    _ id: Project.ID,
    in exports: URL = .temporaryDirectory.appending(path: "Exports", directoryHint: .isDirectory),
    progress: @escaping @Sendable (Double) -> Void = { _ in }
  ) async throws -> ExportedProject {
    let folder = exports.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try? FileManager.default.removeItem(at: exports)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    do {
      return try await read { db in
        guard let project = try Project.find(id).fetchOne(db) else { throw CocoaError(.fileNoSuchFile) }
        let url = folder.appending(path: "\(cleaned(project.name)).zip", directoryHint: .notDirectory)
        let manifest = try writeZIP(of: project, to: url, in: db, progress: progress)
        guard try Archive(url: url, accessMode: .read)["project.json"] != nil else { throw CocoaError(.fileWriteUnknown) }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        return ExportedProject(url: url, byteCount: size, manifest: manifest)
      }
    } catch {
      try? FileManager.default.removeItem(at: folder)
      throw error
    }
  }
}

private func writeZIP(
  of project: Project, to url: URL, in db: Database, progress: (Double) -> Void
) throws -> ProjectManifest {
  let zip = try Archive(url: url, accessMode: .create)
  var manifest = try ProjectManifest(of: project, in: db)
  let files = try StoredFile.where { $0.projectID.eq(project.id) }.order { ($0.addedAt, $0.id) }.fetchAll(db)
  let paths = ExportPaths(for: manifest, files: files)
  let totalSize = files.reduce(0) { $0 + $1.byteCount }
  var writtenSize = 0

  for file in files {
    var entry = ProjectManifest.File(id: file.id, name: file.name, addedAt: file.addedAt)
    if let path = paths.files[file.id], let data = try StoredFile.data(for: file.id, in: db) {
      try zip.add(data, at: path, date: file.addedAt)
      entry.path = path
    }
    manifest.files.append(entry)
    writtenSize += file.byteCount
    if totalSize > 0 { progress(Double(writtenSize) / Double(totalSize)) }
  }
  for plan in manifest.plans {
    guard let path = paths.drawings[plan.id], let markup = try PlanMarkup.find(plan.id).fetchOne(db) else { continue }
    try zip.add(markup.data, at: path, date: plan.createdAt)
    manifest.planDrawings.append(ProjectManifest.Drawing(planID: plan.id, path: path))
  }
  try zip.add(manifest.encoded(), at: "project.json", date: manifest.exportedAt)
  return manifest
}

private let compressedTypes: Set = ["heic", "jpeg", "jpg", "pdf", "png", "usdz"]

extension Archive {
  fileprivate func add(_ data: Data, at path: String, date: Date) throws {
    let isCompressed = compressedTypes.contains(URL(filePath: path).pathExtension.lowercased())
    try addEntry(
      with: path,
      type: .file,
      uncompressedSize: Int64(data.count),
      modificationDate: date,
      compressionMethod: isCompressed ? .none : .deflate
    ) { position, size in
      data.subdata(in: Int(position)..<Int(position) + size)
    }
  }
}
