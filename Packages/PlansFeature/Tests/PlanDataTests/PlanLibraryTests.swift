import Foundation
import ScribelineStore
import Testing

@testable import PlanData

enum TestFile {
  static func make() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appending(path: "house.pdf")
    try Data("pdf".utf8).write(to: url)
    return url
  }
}

struct PlanLibraryTests {
  let database: any DatabaseWriter
  let library: PlanLibrary

  init() throws {
    database = try appDatabase()
    try database.write(SampleData.insert)
    library = PlanLibrary(projectID: SampleData.floor.id, database: database)
  }

  @Test func pagesOfOnePdfShareTheFile() async throws {
    let pages = [
      NewPlanFile.Page(index: 0, size: PlanSize(width: 842, height: 595), title: "House, page 1"),
      NewPlanFile.Page(index: 2, size: PlanSize(width: 595, height: 842), title: "House, page 3"),
    ]
    let ids = try await library.add(NewPlanFile(url: TestFile.make(), kind: .pdf, pages: pages))
    let plans = try await database.read { db in
      try Plan.where { $0.projectID.eq(SampleData.floor.id) }.order { ($0.createdAt, $0.pageIndex) }.fetchAll(db)
    }
    #expect(plans.map(\.id) == ids)
    #expect(plans.map(\.pageIndex) == [0, 2])
    #expect(plans.map(\.title) == ["House, page 1", "House, page 3"])
    #expect(plans.map(\.pageHeight) == [595, 842])
    #expect(Set(plans.map(\.fileID)).count == 1)
    let url = try await database.waitForFile(plans[0].fileID)
    #expect(url.lastPathComponent == "house.pdf")
    #expect(try Data(contentsOf: url) == Data("pdf".utf8))

    try PlanEdits(planID: ids[0], database: database).deletePlan()
    #expect(try await database.read { try StoredFile.fetchCount($0) } == 1)
    try PlanEdits(planID: ids[1], database: database).deletePlan()
    #expect(try await database.read { try StoredFile.fetchCount($0) } == 0)
  }

  @Test func planOpensOnceICloudHasDeliveredTheFile() async throws {
    let ids = try await library.add(
      NewPlanFile(
        url: TestFile.make(),
        kind: .pdf,
        pages: [NewPlanFile.Page(index: 0, size: PlanSize(width: 842, height: 595), title: "House")]
      ))
    let plan = try #require(try await database.read { try Plan.find(ids[0]).fetchOne($0) })
    try await database.write { db in
      try db.execute(sql: "CREATE TEMP TABLE waiting AS SELECT * FROM fileContents")
      try db.execute(sql: "DELETE FROM fileContents")
    }
    #expect(try await database.fileURL(for: plan.fileID) == nil)

    async let url = database.waitForFile(plan.fileID, checkingEvery: .milliseconds(20))
    try await Task.sleep(for: .milliseconds(60))
    try await database.write { db in
      try db.execute(sql: "INSERT INTO fileContents SELECT * FROM waiting")
    }
    #expect(try await Data(contentsOf: url) == Data("pdf".utf8))
  }

  @Test func fileWithoutPagesIsNotStored() async throws {
    let ids = try await library.add(NewPlanFile(url: TestFile.make(), kind: .pdf, pages: []))
    #expect(ids.isEmpty)
    #expect(try await database.read { try StoredFile.fetchCount($0) } == 0)
  }
}
