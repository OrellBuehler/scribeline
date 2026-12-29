import Foundation
import SQLiteData
import ScribelineCore

struct PlanLibrary {
  let database: any DatabaseWriter

  @discardableResult
  func add(_ file: PlanFile, pages: [Int], to projectID: Project.ID) async throws -> [Plan.ID] {
    var plans: [(page: Int, size: PlanPage)] = []
    for page in pages {
      plans.append((page, try await PlanPage.load(from: file.url, pageIndex: page)))
    }
    let stored = try await PlanFiles.add(file.url, to: projectID)
    return []
  }
}
