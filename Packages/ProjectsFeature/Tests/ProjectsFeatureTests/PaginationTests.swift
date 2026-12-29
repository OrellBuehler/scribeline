import Testing
@testable import ProjectsFeature

struct PaginationTests {
  @Test func fillsAPageBeforeStartingTheNext() {
    #expect(paginate(heights: [40, 40, 40], pageHeight: 100, spacing: 10) == [[0, 1], [2]])
  }

  @Test func countsTheSpacing() {
    #expect(paginate(heights: [50, 50], pageHeight: 100, spacing: 0) == [[0, 1]])
    #expect(paginate(heights: [50, 50], pageHeight: 100, spacing: 1) == [[0], [1]])
  }

  @Test func givesABlockAsTallAsThePageItsOwnPage() {
    #expect(paginate(heights: [10, 100, 10], pageHeight: 100, spacing: 5) == [[0], [1], [2]])
    #expect(paginate(heights: [], pageHeight: 100, spacing: 5) == [])
  }
}
