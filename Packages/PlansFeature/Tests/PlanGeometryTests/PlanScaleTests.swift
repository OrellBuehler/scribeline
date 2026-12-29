import Foundation
import ScribelineCore
import Testing
@testable import PlanGeometry

private func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> PlanLine {
    PlanLine(start: PagePoint(x: x1, y: y1), end: PagePoint(x: x2, y: y2))
}

private func scale(_ first: (PlanLine, Length), _ second: (PlanLine, Length)? = nil) throws -> PlanScale {
    try #require(PlanScale(
        reference: ScaleReference(line: first.0, length: first.1),
        check: second.map { ScaleReference(line: $0.0, length: $0.1) }
    ))
}

struct PlanScaleTests {
    @Test func oneDistanceIsNotEnoughToMeasure() throws {
        let scale = try scale((line(0, 0, 100, 0), .meters(4)))
        #expect(scale.status == .unconfirmed)
        #expect(scale.length(of: line(0, 0, 50, 0)) == nil)
    }

    @Test func matchingSecondDistanceConfirms() throws {
        let scale = try scale((line(0, 0, 100, 0), .meters(4)), (line(0, 0, 0, 60), .meters(2.4)))
        #expect(scale.status == .confirmed)
        #expect(scale.expectedCheckLength == .meters(2.4))
        #expect(scale.length(of: line(0, 0, 30, 40)) == .meters(2))
    }

    @Test func confirmedScaleUsesBothDistances() throws {
        let scale = try scale((line(0, 0, 100, 0), .meters(4)), (line(0, 0, 0, 100), .meters(4.04)))
        #expect(scale.length(of: line(0, 0, 100, 0)) == .meters(4.02))
    }

    @Test(arguments: [
        (2450.0, PlanScale.Status.mismatch), (2447, .confirmed), (2354, .confirmed), (2350, .mismatch),
        (240, .mismatch), (0, .mismatch)
    ])
    func toleranceIsTwoPercentOfTheEnteredLength(millimeters: Double, status: PlanScale.Status) throws {
        let scale = try scale((line(0, 0, 100, 0), .meters(4)), (line(0, 0, 0, 60), .millimeters(millimeters)))
        #expect(scale.status == status)
        #expect((scale.length(of: line(0, 0, 1, 1)) != nil) == (status == .confirmed))
    }

    @Test func rejectsUselessDistances() {
        #expect(PlanScale(reference: ScaleReference(line: line(5, 5, 5, 5), length: .meters(1))) == nil)
        #expect(PlanScale(reference: ScaleReference(line: line(0, 0, 5, 5), length: .zero)) == nil)
        #expect(PlanScale(reference: ScaleReference(line: line(0, 0, 5, 5), length: .meters(-1))) == nil)
    }

    @Test func sameDistanceTwiceIsNoCheck() throws {
        let scale = try scale((line(0, 0, 100, 0), .meters(4)))
        #expect(!scale.isSeparateDistance(line(0, 0, 100, 0)))
        #expect(!scale.isSeparateDistance(line(99, 1, 1, 1)))
        #expect(scale.isSeparateDistance(line(0, 0, 50, 0)))
        #expect(scale.isSeparateDistance(line(0, 0, 0, 100)))
        #expect(scale.isSeparateDistance(line(0, 50, 100, 50)))
    }

    @Test func readsTheScaleOfAPlan() {
        var plan = Plan(projectID: UUID(), title: "", fileID: UUID(), kind: .pdf, pageWidth: 842, pageHeight: 595)
        #expect(PlanScale(plan) == nil)
        plan.scale = ScaleReference(line: line(0, 0, 100, 0), length: .meters(4))
        #expect(PlanScale(plan)?.status == .unconfirmed)
        plan.scaleCheck = ScaleReference(line: line(0, 0, 0, 100), length: .meters(4))
        #expect(PlanScale(plan)?.status == .confirmed)
    }
}
