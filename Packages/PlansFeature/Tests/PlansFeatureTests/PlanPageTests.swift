import PDFKit
import PlanData
import Testing
import UIKit

@testable import PlansFeature

struct PlanPageTests {
  @Test func pdfKeepsItsSizeAndOrientation() async throws {
    let page = try await PlanPage.load(from: TestPlan.pdf(), pageIndex: 0)
    #expect(page.size == PlanSize(width: 400, height: 300))
    let pixels = try #require(await page.preview(maxPixel: 400)).pixels
    #expect(pixels[20, 20] == .red)
    #expect(pixels[380, 20] == .white)
    #expect(pixels[20, 280] == .white)
  }

  @Test func rotatedPdfIsShownTheWayItReads() async throws {
    let page = try await PlanPage.load(from: TestPlan.pdf(rotation: 90), pageIndex: 0)
    #expect(page.size == PlanSize(width: 300, height: 400))
    let pixels = try #require(await page.preview(maxPixel: 400)).pixels
    #expect(pixels[280, 20] == .red)
    #expect(pixels[20, 20] == .white)
    #expect(pixels[280, 380] == .white)
  }

  @Test func croppedPdfShowsOnlyTheCrop() async throws {
    let crop = CGRect(x: 20, y: 60, width: 200, height: 220)
    let page = try await PlanPage.load(from: TestPlan.pdf(crop: crop), pageIndex: 0)
    #expect(page.size == PlanSize(width: 200, height: 220))
    let pixels = try #require(await page.preview(maxPixel: 220)).pixels
    #expect(pixels[10, 10] == .red)
    #expect(pixels[190, 10] == .white)
    #expect(pixels[10, 210] == .white)
  }

  @Test func photoFollowsItsOrientationFlag() async throws {
    let page = try await PlanPage.load(from: TestPlan.photo(orientation: .right), pageIndex: 0)
    #expect(page.size == PlanSize(width: 1500, height: 2000))
    let pixels = try #require(await page.preview(maxPixel: 400)).pixels
    #expect(pixels[280, 20] == .red)
    #expect(pixels[20, 20] == .white)
  }

  @Test func missingPageAndBrokenFileAreReported() async throws {
    await #expect(throws: PlanFileError.unreadable) {
      try await PlanPage.load(from: TestPlan.pdf(), pageIndex: 5)
    }
    await #expect(throws: PlanFileError.unreadable) {
      try await PlanFile.copy(from: TestPlan.write(Data("no plan".utf8), name: "broken.pdf"))
    }
  }

  @Test func protectedPdfIsReported() async throws {
    let url = try TestPlan.pdf(password: "secret")
    await #expect(throws: PlanFileError.passwordProtected) {
      try await PlanFile.copy(from: url)
    }
  }

  @Test func filesAreCopiedWithTitleAndPageCount() async throws {
    let pdf = try await PlanFile.copy(from: TestPlan.pdf(pages: 3))
    defer { pdf.discard() }
    #expect(pdf.title == "plan")
    #expect(pdf.kind == .pdf)
    #expect(pdf.pageCount == 3)
    let plans = try await pdf.newPlans(from: [0, 2])
    #expect(plans.pages.map(\.index) == [0, 2])
    #expect(plans.pages.map(\.title) == ["plan, page 1", "plan, page 3"])
    #expect(try await pdf.newPlans(from: [1]).pages.map(\.title) == ["plan"])
    let photo = try await PlanFile.copy(from: TestPlan.photo())
    defer { photo.discard() }
    #expect(photo.kind == .image)
    #expect(photo.pageCount == 1)
  }
}
