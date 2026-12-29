import PDFKit
import ScribelineStore
import Testing
import UIKit
@testable import ProjectsFeature

@MainActor
struct SummaryTests {
  private func contents(_ change: (Database) throws -> Void = { _ in }) throws -> ProjectContents.Value {
    let database = try appDatabase()
    try database.write(SampleData.insert)
    try database.write { try change($0) }
    return try database.read { try ProjectContents(projectID: SampleData.floor.id).fetch($0) }
  }

  @Test func listsStepsAndMeasurements() throws {
    let document = try #require(PDFDocument(data: ProjectSummary.pdf(contents(), images: [:])))
    let text = try #require(document.string)
    #expect(document.pageCount == 1)
    #expect(text.contains("Oak floor"))
    #expect(text.contains("4. Fit the skirting boards"))
    #expect(text.contains("Length of the first row"))
    #expect(text.contains("5200"))
  }

  @Test func longNotesContinueOnTheNextPage() throws {
    let notes = (1...120).map { "Line \($0)" }.joined(separator: "\n")
    let contents = try contents { try Step.setNotes(notes, id: SampleData.steps[1].id, in: $0) }
    let document = try #require(PDFDocument(data: ProjectSummary.pdf(contents, images: [:])))
    #expect(document.pageCount > 1)
    #expect(document.string?.contains("Line 120") == true)
  }

  @Test func usesTheProjectNameForTheFile() throws {
    let contents = try contents { try Project.find(SampleData.floor.id).update { $0.name = "Hall/Stairs" }.execute($0) }
    let url = try ProjectSummary.write(contents, images: [:])
    #expect(url.lastPathComponent == "Hall-Stairs.pdf")
    #expect(try Data(contentsOf: url).starts(with: Data("%PDF".utf8)))
  }
}
