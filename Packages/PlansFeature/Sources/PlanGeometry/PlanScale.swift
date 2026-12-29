import Foundation

public struct ReferenceDistance: Hashable, Codable, Sendable {
    public var line: PlanLine
    public var millimetres: Double

    public init?(line: PlanLine, millimetres: Double) {
        guard line.length > 0, millimetres > 0, line.length.isFinite, millimetres.isFinite else { return nil }
        self.line = line
        self.millimetres = millimetres
    }

    public var millimetresPerPoint: Double {
        millimetres / line.length
    }
}

public struct PlanScale: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case unconfirmed
        case confirmed
        case mismatch
    }

    public static let tolerance = 0.02

    public var reference: ReferenceDistance
    public var check: ReferenceDistance?

    public init(reference: ReferenceDistance, check: ReferenceDistance? = nil) {
        self.reference = reference
        self.check = check
    }

    public var expectedCheckMillimetres: Double? {
        check.map { $0.line.length * reference.millimetresPerPoint }
    }

    public var deviation: Double? {
        guard let check, let expectedCheckMillimetres else { return nil }
        return abs(expectedCheckMillimetres - check.millimetres) / check.millimetres
    }

    public var status: Status {
        guard let deviation else { return .unconfirmed }
        return deviation <= Self.tolerance ? .confirmed : .mismatch
    }

    public var millimetresPerPoint: Double? {
        guard let check, status == .confirmed else { return nil }
        return (reference.millimetres + check.millimetres) / (reference.line.length + check.line.length)
    }

    public func millimetres(for line: PlanLine) -> Double? {
        millimetresPerPoint.map { $0 * line.length }
    }

    public func isSeparateDistance(_ line: PlanLine) -> Bool {
        let margin = reference.line.length * 0.05
        let a = reference.line
        let sameWay = max(a.start.distance(to: line.start), a.end.distance(to: line.end))
        let reversed = max(a.start.distance(to: line.end), a.end.distance(to: line.start))
        return min(sameWay, reversed) > margin
    }
}
