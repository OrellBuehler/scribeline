public enum LengthUnit: String, CaseIterable, Sendable {
    case mm, cm, m

    var tenthsOfMillimetre: Int {
        switch self {
        case .mm: 10
        case .cm: 100
        case .m: 10_000
        }
    }

    var maxDecimals: Int {
        switch self {
        case .mm: 1
        case .cm: 2
        case .m: 4
        }
    }
}

public enum LengthParseError: Error, Equatable {
    case empty
    case notANumber
    case tooPrecise(LengthUnit)
    case zero
    case tooLong
}

public enum LengthParser {
    static let longest = 10_000_000

    public static func tenthsOfMillimetre(
        from text: String,
        defaultUnit: LengthUnit
    ) throws(LengthParseError) -> Int {
        var rest = text.lowercased().filter { !$0.isNewline }[...]
        rest = trimmed(rest)
        guard !rest.isEmpty else { throw .empty }

        var unit = defaultUnit
        for candidate in [LengthUnit.mm, .cm, .m] where rest.hasSuffix(candidate.rawValue) {
            unit = candidate
            rest = trimmed(rest.dropLast(candidate.rawValue.count))
            break
        }

        let parts = rest.split(omittingEmptySubsequences: false) { $0 == "." || $0 == "," }
        guard parts.count <= 2, let whole = wholeNumber(parts[0]) else { throw .notANumber }

        let decimals = parts.count == 2 ? parts[1] : ""
        guard parts.count == 1 || !decimals.isEmpty, decimals.allSatisfy(isDigit) else {
            throw .notANumber
        }
        // "1.234" in mm could mean 1234 mm or 1.234 m, so it is refused instead of guessed.
        guard decimals.count <= unit.maxDecimals else { throw .tooPrecise(unit) }

        guard whole <= longest / unit.tenthsOfMillimetre else { throw .tooLong }
        var step = unit.tenthsOfMillimetre
        var result = whole * step
        for digit in decimals {
            step /= 10
            result += (digit.wholeNumberValue ?? 0) * step
        }

        guard result > 0 else { throw .zero }
        guard result <= longest else { throw .tooLong }
        return result
    }

    private static func wholeNumber(_ text: Substring) -> Int? {
        let groups = text.split(omittingEmptySubsequences: false) {
            $0 == "'" || $0 == "’" || $0.isWhitespace
        }
        guard groups.allSatisfy({ !$0.isEmpty && $0.allSatisfy(isDigit) }) else { return nil }
        if groups.count > 1 {
            guard groups[0].count <= 3, groups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        }
        let digits = groups.joined()
        return digits.count > 9 ? .max : Int(digits)
    }

    private static func isDigit(_ character: Character) -> Bool {
        ("0"..."9").contains(character)
    }

    private static func trimmed(_ text: Substring) -> Substring {
        var text = text
        while text.first?.isWhitespace == true { text.removeFirst() }
        while text.last?.isWhitespace == true { text.removeLast() }
        return text
    }
}
