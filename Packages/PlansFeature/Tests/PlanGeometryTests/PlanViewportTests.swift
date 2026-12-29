import Foundation
import ScribelineCore
import Testing
@testable import PlanGeometry

struct PlanViewportTests {
    @Test func convertsBothWays() {
        let viewport = PlanViewport(origin: CGPoint(x: -120, y: 40), zoom: 2.5)
        let point = PagePoint(x: 100, y: 60)
        #expect(viewport.viewPoint(for: point) == CGPoint(x: 130, y: 190))
        #expect(viewport.pagePoint(for: CGPoint(x: 130, y: 190)) == point)
    }

    @Test func clampsToThePage() {
        let size = PlanSize(width: 842, height: 595)
        #expect(size.clamp(PagePoint(x: -4, y: 700)) == PagePoint(x: 0, y: 595))
        #expect(size.clamp(PagePoint(x: 10, y: 20)) == PagePoint(x: 10, y: 20))
    }
}

struct LineDraftTests {
    @Test func previewFollowsTheCrosshairUntilTheEndIsSet() {
        var draft = LineDraft()
        #expect(draft.preview(to: PagePoint(x: 1, y: 1)) == nil)
        draft.place(PagePoint(x: 0, y: 0))
        #expect(draft.preview(to: PagePoint(x: 3, y: 4))?.length == 5)
        draft.place(PagePoint(x: 6, y: 8))
        #expect(draft.preview(to: PagePoint(x: 3, y: 4))?.length == 10)
    }

    @Test func ignoresAZeroLengthLineAndAThirdPoint() {
        var draft = LineDraft()
        draft.place(PagePoint(x: 1, y: 1))
        let first = draft.place(PagePoint(x: 1, y: 1))
        #expect(!first)
        let second = draft.place(PagePoint(x: 2, y: 1))
        #expect(second)
        let third = draft.place(PagePoint(x: 9, y: 9))
        #expect(!third)
        #expect(draft.line?.end == PagePoint(x: 2, y: 1))
    }
}
