import ScribelineCore
import Testing
@testable import PlanGeometry

struct ScaleSetupTests {
    private func setupWithReference() -> ScaleSetup {
        var setup = ScaleSetup()
        setup.place(PagePoint(x: 0, y: 0))
        setup.place(PagePoint(x: 100, y: 0))
        setup.enter(.millimeters(4000))
        return setup
    }

    @Test func walksFromFirstPointToConfirmedScale() {
        var setup = ScaleSetup()
        #expect(setup.step == .referenceLine)
        setup.place(PagePoint(x: 0, y: 0))
        #expect(setup.step == .referenceLine)
        setup.place(PagePoint(x: 100, y: 0))
        #expect(setup.step == .referenceLength)
        setup.enter(.millimeters(4000))
        #expect(setup.step == .checkLine)
        setup.place(PagePoint(x: 0, y: 0))
        setup.place(PagePoint(x: 0, y: 60))
        #expect(setup.step == .checkLength)
        setup.enter(.millimeters(2410))
        #expect(setup.step == .confirmed)
        #expect(setup.scale?.metersPerPageUnit != nil)
    }

    @Test func mismatchCanRepeatOnlyTheCheck() {
        var setup = setupWithReference()
        setup.place(PagePoint(x: 0, y: 0))
        setup.place(PagePoint(x: 0, y: 60))
        setup.enter(.millimeters(3000))
        #expect(setup.step == .mismatch)
        #expect(!setup.canPlacePoint)
        setup.repeatCheck()
        #expect(setup.step == .checkLine)
        #expect(setup.scale?.reference.length == .meters(4))
    }

    @Test func startOverForgetsEverything() {
        var setup = setupWithReference()
        setup.startOver()
        #expect(setup == ScaleSetup())
    }

    @Test func secondDistanceMustDifferFromTheFirst() {
        var setup = setupWithReference()
        let first = setup.place(PagePoint(x: 100, y: 1))
        #expect(first)
        let second = setup.place(PagePoint(x: 1, y: 0))
        #expect(!second)
        #expect(setup.step == .checkLine)
        let third = setup.place(PagePoint(x: 100, y: 80))
        #expect(third)
        #expect(setup.step == .checkLength)
    }

    @Test func keepsTheLineWhenTheLengthIsWrong() {
        var setup = ScaleSetup()
        setup.place(PagePoint(x: 0, y: 0))
        setup.place(PagePoint(x: 100, y: 0))
        let accepted = setup.enter(.zero)
        #expect(!accepted)
        #expect(setup.step == .referenceLength)
    }

    @Test func lengthWithoutLineIsIgnored() {
        var setup = ScaleSetup()
        setup.enter(.millimeters(4000))
        #expect(setup == ScaleSetup())
    }

    @Test func undoStepsBackOnePointAtATime() {
        var setup = ScaleSetup()
        setup.place(PagePoint(x: 0, y: 0))
        setup.place(PagePoint(x: 100, y: 0))
        setup.undo()
        #expect(setup.draft.start != nil)
        #expect(setup.step == .referenceLine)
        setup.undo()
        #expect(setup.draft.start == nil)
    }
}
