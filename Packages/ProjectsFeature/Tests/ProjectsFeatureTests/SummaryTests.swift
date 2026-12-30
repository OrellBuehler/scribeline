import PDFKit
import ScribelineStore
import SwiftUI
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

  @Test func portraitPhotosKeepTheirSpace() throws {
    let photo = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400)).image { $0.fill(CGRect(x: 0, y: 0, width: 300, height: 400)) }
    let image = try #require(ImageRenderer(content: SummaryBlock.photos([photo], isIndented: true)).uiImage)
    #expect(image.size.height == SummaryBlock.photoSize)
  }

  @Test func mentionsPhotosThatAreMissing() throws {
    let contents = try contents { db in
      let photo = Photo(projectID: SampleData.floor.id, stepID: SampleData.steps[0].id, fileID: UUID())
      try Photo.insert { photo }.execute(db)
    }
    let document = try #require(PDFDocument(data: ProjectSummary.pdf(contents, images: [:])))
    #expect(document.string?.contains("Photos missing on this device") == true)
  }

  @Test func startsWithTheFinishedWork() throws {
    let photo = Photo(projectID: SampleData.floor.id, stepID: SampleData.steps[0].id, fileID: UUID(), showsResult: true)
    let contents = try contents { try Photo.insert { photo }.execute($0) }
    let blocks = SummaryBlock.blocks(for: contents, images: [photo.id: UIImage()])
    guard case .heading("Finished work") = blocks[1], case .photos(let images, isIndented: false) = blocks[2] else {
      Issue.record("The finished work is missing")
      return
    }
    #expect(images.count == 1)
    #expect(blocks.count { if case .photos = $0 { true } else { false } } == 1)
  }

  @Test func endsWithTheProjectPhotos() throws {
    let photo = Photo(projectID: SampleData.floor.id, fileID: UUID())
    let contents = try contents { try Photo.insert { photo }.execute($0) }
    let blocks = SummaryBlock.blocks(for: contents, images: [photo.id: UIImage()])
    guard case .heading("Project photos") = blocks[blocks.count - 2], case .photos(let images, isIndented: false) = blocks[blocks.count - 1] else {
      Issue.record("The project photos are missing")
      return
    }
    #expect(images.count == 1)
  }

  @Test func usesTheProjectNameForTheFile() throws {
    let contents = try contents { try Project.find(SampleData.floor.id).update { $0.name = "Hall/Stairs" }.execute($0) }
    let url = try ProjectSummary.write(contents, images: [:])
    #expect(url.lastPathComponent == "Hall-Stairs.pdf")
    #expect(try Data(contentsOf: url).starts(with: Data("%PDF".utf8)))
  }
}
