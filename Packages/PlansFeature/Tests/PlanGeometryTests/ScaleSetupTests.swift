import Testing
@testable import PlanGeometry

struct ScaleSetupTests {
    private func setupWithReference() throws -> ScaleSetup {
        var setup = ScaleSetup()
        setup.place(PlanPoint(x: 0, y: 0))
        setup.place(PlanPoint(x: 100, y: 0))
        try setup.enterLength(millimetres: 4000)
        return setup
    }

    @Test func walksFromFirstPointToConfirmedScale() throws {
        var setup = ScaleSetup()
        #expect(setup.step == .referenceLine)
        setup.place(PlanPoint(x: 0, y: 0))
        #expect(setup.step == .referenceLine)
        setup.place(PlanPoint(x: 100, y: 0))
        #expect(setup.step == .referenceLength)
        try setup.enterLength(millimetres: 4000)
        #expect(setup.step == .checkLine)
        setup.place(PlanPoint(x: 0, y: 0))
        setup.place(PlanPoint(x: 0, y: 60))
        #expect(setup.step == .checkLength)
        try setup.enterLength(millimetres: 2410)
        #expect(setup.step == .confirmed)
        #expect(setup.scale?.millimetresPerPoint != nil)
    }

    @Test func mismatchCanRepeatOnlyTheCheck() throws {
        var setup = try setupWithReference()
        setup.place(PlanPoint(x: 0, y: 0))
        setup.place(PlanPoint(x: 0, y: 60))
        try setup.enterLength(millimetres: 3000)
        #expect(setup.step == .mismatch)
        #expect(!setup.canPlacePoint)
        setup.repeatCheck()
        #expect(setup.step == .checkLine)
        #expect(setup.scale?.reference.millimetres == 4000)
    }

    @Test func startOverForgetsEverything() throws {
        var setup = try setupWithReference()
        setup.startOver()
        #expect(setup == ScaleSetup())
    }

    @Test func secondDistanceMustDifferFromTheFirst() throws {
        var setup = try setupWithReference()
        let first = setup.place(PlanPoint(x: 100, y: 1))
        #expect(first)
        let second = setup.place(PlanPoint(x: 1, y: 0))
        #expect(!second)
        #expect(setup.step == .checkLine)
        let third = setup.place(PlanPoint(x: 100, y: 80))
        #expect(third)
        #expect(setup.step == .checkLength)
    }

    @Test func keepsTheLineWhenTheLengthIsWrong() throws {
        var setup = ScaleSetup()
        setup.place(PlanPoint(x: 0, y: 0))
        setup.place(PlanPoint(x: 100, y: 0))
        #expect(throws: ScaleSetup.LengthProblem.notPositive) { try setup.enterLength(millimetres: 0) }
        #expect(setup.step == .referenceLength)
    }

    @Test func lengthWithoutLineIsIgnored() throws {
        var setup = ScaleSetup()
        try setup.enterLength(millimetres: 4000)
        #expect(setup == ScaleSetup())
    }

    @Test func undoStepsBackOnePointAtATime() {
        var setup = ScaleSetup()
        setup.place(PlanPoint(x: 0, y: 0))
        setup.place(PlanPoint(x: 100, y: 0))
        setup.undo()
        #expect(setup.draft.start != nil)
        #expect(setup.step == .referenceLine)
        setup.undo()
        #expect(setup.draft.start == nil)
    }

    @Test func continuesAnUnconfirmedScale() throws {
        let reference = try #require(ReferenceDistance(
            line: PlanLine(start: PlanPoint(x: 0, y: 0), end: PlanPoint(x: 10, y: 0)),
            millimetres: 100
        ))
        #expect(ScaleSetup(continuing: PlanScale(reference: reference)).step == .checkLine)
    }
}
