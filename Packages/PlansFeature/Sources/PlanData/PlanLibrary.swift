import Foundation
import ScribelineStore

package struct NewPlanFile: Sendable {
  package struct Page: Sendable {
    package let index: Int
    package let size: PlanSize
    package let title: String

    package init(index: Int, size: PlanSize, title: String) {
      self.index = index
      self.size = size
      self.title = title
    }
  }

  package let url: URL
  package let kind: PlanKind
  package let pages: [Page]

  package init(url: URL, kind: PlanKind, pages: [Page]) {
    self.url = url
    self.kind = kind
    self.pages = pages
  }
}

package struct PlanLibrary: Sendable {
  let projectID: Project.ID
  let database: any DatabaseWriter

  package init(projectID: Project.ID, database: any DatabaseWriter) {
    self.projectID = projectID
    self.database = database
  }

  @discardableResult
  package func add(_ file: NewPlanFile) async throws -> [Plan.ID] {
    guard !file.pages.isEmpty else { return [] }
    let data = try Data(contentsOf: file.url, options: .mappedIfSafe)
    return try await database.write { db in
      let stored = try StoredFile.add(data, name: file.url.lastPathComponent, to: projectID, in: db)
      let plans = file.pages.map { page in
        Plan(
          projectID: projectID,
          title: page.title,
          fileID: stored.id,
          kind: file.kind,
          pageIndex: page.index,
          pageWidth: page.size.width,
          pageHeight: page.size.height
        )
      }
      try Plan.insert { plans }.execute(db)
      return plans.map(\.id)
    }
  }
}

extension DatabaseReader {
  package func waitForFile(_ id: StoredFile.ID, checkingEvery interval: Duration = .seconds(2)) async throws -> URL {
    while true {
      if let url = try await fileURL(for: id) { return url }
      try await Task.sleep(for: interval)
    }
  }
}
