import Foundation
import SQLiteData
import ScribelineCore

extension StoredFile {
  @discardableResult
  public static func add(
    _ data: Data, name: String, to projectID: Project.ID, id: StoredFile.ID = UUID(), addedAt: Date = Date(),
    in db: Database
  ) throws -> StoredFile {
    let file = StoredFile(id: id, projectID: projectID, name: name, byteCount: data.count, addedAt: addedAt)
    try StoredFile.insert { file }.execute(db)
    try FileContent.insert { FileContent(storedFileID: file.id, data: data) }.execute(db)
    return file
  }

  public static func data(for id: StoredFile.ID, in db: Database) throws -> Data? {
    try FileContent.find(id).fetchOne(db)?.data
  }

  func write(to url: URL, in db: Database) throws -> Bool {
    guard let data = try Self.data(for: id, in: db) else { return false }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url, options: .atomic)
    return true
  }

  var relativePath: String {
    let parts = name.unicodeScalars.split(separator: "/").map(String.init).filter { $0 != "." && $0 != ".." }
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
  public func fileURL(for id: StoredFile.ID) async throws -> URL? {
    try await read { db in
      guard let file = try StoredFile.find(id).fetchOne(db) else { return nil }
      let url = fileCache.appending(path: "\(id.uuidString)/\(file.relativePath)", directoryHint: .notDirectory)
      if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) { return url }
      return try file.write(to: url, in: db) ? url : nil
    }
  }

  @discardableResult
  public func copyFiles(_ ids: [StoredFile.ID], to folder: URL) async throws -> [URL]? {
    try await read { db in
      var urls: [URL] = []
      for id in ids {
        guard let file = try StoredFile.find(id).fetchOne(db) else { return nil }
        var url = folder.appending(path: file.relativePath, directoryHint: .notDirectory)
        if urls.contains(url) {
          url = folder.appending(path: "\(id.uuidString)/\(file.relativePath)", directoryHint: .notDirectory)
        }
        guard try file.write(to: url, in: db) else { return nil }
        urls.append(url)
      }
      return urls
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
