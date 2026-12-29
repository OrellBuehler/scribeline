import Foundation
import SQLiteData
import ScribelineCore

extension StoredFile {
  @discardableResult
  public static func add(_ data: Data, name: String, to projectID: Project.ID, in db: Database) throws -> StoredFile {
    let file = StoredFile(projectID: projectID, name: name, byteCount: data.count)
    try StoredFile.insert { file }.execute(db)
    try FileContent.insert { FileContent(storedFileID: file.id, data: data) }.execute(db)
    return file
  }

  public static func data(for id: StoredFile.ID, in db: Database) throws -> Data {
    guard let content = try FileContent.find(id).fetchOne(db) else {
      throw CocoaError(.fileNoSuchFile)
    }
    return content.data
  }

  var relativePath: String {
    let parts = name.split(separator: "/").filter { $0 != "." && $0 != ".." }
    return parts.isEmpty ? id.uuidString : parts.joined(separator: "/")
  }
}

extension DatabaseWriter {
  @discardableResult
  public func addFile(at url: URL, name: String? = nil, to projectID: Project.ID) async throws -> StoredFile {
    #if canImport(Darwin)
      let isScoped = url.startAccessingSecurityScopedResource()
      defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
    #endif
    let data = try Data(contentsOf: url, options: .mappedIfSafe)
    return try await write { db in
      try StoredFile.add(data, name: name ?? url.lastPathComponent, to: projectID, in: db)
    }
  }
}

extension DatabaseReader {
  public func fileURL(for id: StoredFile.ID) async throws -> URL {
    let folder = fileCache.appending(path: id.uuidString, directoryHint: .isDirectory)
    return try await copyFiles([id], to: folder)[0]
  }

  @discardableResult
  public func copyFiles(_ ids: [StoredFile.ID], to folder: URL) async throws -> [URL] {
    try await read { db in
      try ids.map { id in
        guard let file = try StoredFile.find(id).fetchOne(db) else {
          throw CocoaError(.fileNoSuchFile)
        }
        let url = folder.appending(path: file.relativePath, directoryHint: .notDirectory)
        guard !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return url }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try StoredFile.data(for: id, in: db).write(to: url, options: .atomic)
        return url
      }
    }
  }

  public func removeCachedFilesWithoutRecord() async throws {
    let known = try await read { db in
      Set(try StoredFile.select(\.id).fetchAll(db).map(\.uuidString))
    }
    let cached = (try? FileManager.default.contentsOfDirectory(at: fileCache, includingPropertiesForKeys: nil)) ?? []
    for folder in cached where !known.contains(folder.lastPathComponent) {
      try FileManager.default.removeItem(at: folder)
    }
  }
}

let fileCache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "StoredFiles", directoryHint: .isDirectory)
