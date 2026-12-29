import Testing
@testable import PlanGeometry

struct PlanViewportTests {
    @Test func convertsBothWays() {
        let viewport = PlanViewport(originX: -120, originY: 40, zoom: 2.5)
        let point = PlanPoint(x: 100, y: 60)
        #expect(viewport.viewPoint(for: point) == PlanPoint(x: 130, y: 190))
        #expect(viewport.planPoint(for: PlanPoint(x: 130, y: 190)) == point)
    }

    @Test func clampsToThePage() {
        let size = PlanSize(width: 842, height: 595)
        #expect(size.clamp(PlanPoint(x: -4, y: 700)) == PlanPoint(x: 0, y: 595))
        #expect(size.clamp(PlanPoint(x: 10, y: 20)) == PlanPoint(x: 10, y: 20))
    }
}

struct LineDraftTests {
    @Test func previewFollowsTheCrosshairUntilTheEndIsSet() {
        var draft = LineDraft()
        #expect(draft.preview(to: PlanPoint(x: 1, y: 1)) == nil)
        draft.place(PlanPoint(x: 0, y: 0))
        #expect(draft.preview(to: PlanPoint(x: 3, y: 4))?.length == 5)
        draft.place(PlanPoint(x: 6, y: 8))
        #expect(draft.preview(to: PlanPoint(x: 3, y: 4))?.length == 10)
    }

    @Test func ignoresAZeroLengthLineAndAThirdPoint() {
        var draft = LineDraft()
        draft.place(PlanPoint(x: 1, y: 1))
        let first = draft.place(PlanPoint(x: 1, y: 1))
        #expect(!first)
        let second = draft.place(PlanPoint(x: 2, y: 1))
        #expect(second)
        let third = draft.place(PlanPoint(x: 9, y: 9))
        #expect(!third)
        #expect(draft.line?.end == PlanPoint(x: 2, y: 1))
    }
}
