import Testing
@testable import PlanGeometry

private func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> PlanLine {
    PlanLine(start: PlanPoint(x: x1, y: y1), end: PlanPoint(x: x2, y: y2))
}

private func distance(_ line: PlanLine, _ millimetres: Double) throws -> ReferenceDistance {
    try #require(ReferenceDistance(line: line, millimetres: millimetres))
}

struct PlanScaleTests {
    @Test func oneDistanceIsNotEnoughToMeasure() throws {
        let scale = PlanScale(reference: try distance(line(0, 0, 100, 0), 4000))
        #expect(scale.status == .unconfirmed)
        #expect(scale.millimetres(for: line(0, 0, 50, 0)) == nil)
    }

    @Test func matchingSecondDistanceConfirms() throws {
        let scale = PlanScale(
            reference: try distance(line(0, 0, 100, 0), 4000),
            check: try distance(line(0, 0, 0, 60), 2400)
        )
        #expect(scale.status == .confirmed)
        #expect(scale.deviation == 0)
        let diagonal = try #require(scale.millimetres(for: line(0, 0, 30, 40)))
        #expect(abs(diagonal - 2000) < 0.001)
    }

    @Test func confirmedScaleUsesBothDistances() throws {
        let scale = PlanScale(
            reference: try distance(line(0, 0, 100, 0), 4000),
            check: try distance(line(0, 0, 0, 100), 4040)
        )
        let perPoint = try #require(scale.millimetresPerPoint)
        #expect(abs(perPoint - 40.2) < 0.001)
    }

    @Test(arguments: [(2450.0, PlanScale.Status.mismatch), (2447, .confirmed), (2354, .confirmed), (2350, .mismatch), (240, .mismatch)])
    func toleranceIsTwoPercentOfTheEnteredLength(millimetres: Double, status: PlanScale.Status) throws {
        let scale = PlanScale(
            reference: try distance(line(0, 0, 100, 0), 4000),
            check: try distance(line(0, 0, 0, 60), millimetres)
        )
        #expect(scale.status == status)
        #expect((scale.millimetresPerPoint != nil) == (status == .confirmed))
    }

    @Test func rejectsUselessDistances() {
        #expect(ReferenceDistance(line: line(5, 5, 5, 5), millimetres: 1000) == nil)
        #expect(ReferenceDistance(line: line(0, 0, 5, 5), millimetres: 0) == nil)
        #expect(ReferenceDistance(line: line(0, 0, 5, 5), millimetres: -1) == nil)
        #expect(ReferenceDistance(line: line(0, 0, 5, 5), millimetres: .nan) == nil)
        #expect(ReferenceDistance(line: line(0, 0, 5, 5), millimetres: .infinity) == nil)
    }

    @Test func sameDistanceTwiceIsNoCheck() throws {
        let scale = PlanScale(reference: try distance(line(0, 0, 100, 0), 4000))
        #expect(!scale.isSeparateDistance(line(0, 0, 100, 0)))
        #expect(!scale.isSeparateDistance(line(99, 1, 1, 1)))
        #expect(scale.isSeparateDistance(line(0, 0, 50, 0)))
        #expect(scale.isSeparateDistance(line(0, 0, 0, 100)))
        #expect(scale.isSeparateDistance(line(0, 50, 100, 50)))
    }
}
