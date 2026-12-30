import Foundation
import PDFKit
import PlanData
import ScribelineStore
import UniformTypeIdentifiers

struct PlanFile: Identifiable, Sendable {
  let id = UUID()
  let url: URL
  let title: String
  let kind: PlanKind
  let pageCount: Int

  @concurrent static func copy(from source: URL) async throws -> PlanFile {
    let isScoped = source.startAccessingSecurityScopedResource()
    defer {
      if isScoped { source.stopAccessingSecurityScopedResource() }
    }
    let url = try temporaryURL(named: source.lastPathComponent)
    try FileManager.default.copyItem(at: source, to: url)
    return try PlanFile(url: url, title: source.deletingPathExtension().lastPathComponent)
  }

  @concurrent static func write(_ data: Data, title: String, type: UTType) async throws -> PlanFile {
    let url = try temporaryURL(named: "\(title).\(type.preferredFilenameExtension ?? "jpg")")
    try data.write(to: url)
    return try PlanFile(url: url, title: title)
  }

  init(url: URL, title: String) throws {
    self.url = url
    self.title = title
    if let document = PDFDocument(url: url) {
      guard !document.isLocked else { throw PlanFileError.passwordProtected }
      guard document.pageCount > 0 else { throw PlanFileError.unreadable }
      kind = .pdf
      pageCount = document.pageCount
    } else {
      guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0
      else { throw PlanFileError.unreadable }
      kind = .image
      pageCount = 1
    }
  }

  @concurrent func newPlans(from indices: [Int]) async throws -> NewPlanFile {
    var pages: [NewPlanFile.Page] = []
    for index in indices {
      let size = try await PlanPage.load(from: url, pageIndex: index).size
      let title =
        indices.count > 1 ? String(localized: "\(title), page \(index + 1)", bundle: .module) : title
      pages.append(NewPlanFile.Page(index: index, size: size, title: title))
    }
    return NewPlanFile(url: url, kind: kind, pages: pages)
  }

  func discard() {
    try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
  }

  private static func temporaryURL(named name: String) throws -> URL {
    let folder = URL.temporaryDirectory.appending(path: "plan-import-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appending(path: name)
  }
}
