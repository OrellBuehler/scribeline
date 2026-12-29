import Testing
@testable import MeasurementInput

@Suite struct LengthParserTests {
    @Test(arguments: [
        ("2450", LengthUnit.mm, 24_500),
        ("2450,5", .mm, 24_505),
        ("2450.5 mm", .cm, 24_505),
        ("245", .cm, 24_500),
        ("245,05", .cm, 24_505),
        ("2,45 m", .mm, 24_500),
        ("2.450m", .mm, 24_500),
        ("1.234", .m, 12_340),
        ("0,0001 m", .mm, 1),
        (" 12 CM ", .mm, 1_200),
        ("1'234.5", .mm, 12_345),
        ("1’234", .mm, 12_340),
        ("12 345 mm", .m, 123_450),
        ("1000 m", .mm, 10_000_000),
    ])
    func reads(text: String, unit: LengthUnit, expected: Int) throws {
        #expect(try LengthParser.tenthsOfMillimetre(from: text, defaultUnit: unit) == expected)
    }

    @Test(arguments: [
        ("", LengthUnit.mm, LengthParseError.empty),
        ("   ", .mm, .empty),
        ("mm", .mm, .notANumber),
        ("abc", .mm, .notANumber),
        ("-5", .mm, .notANumber),
        ("1.234,5", .mm, .notANumber),
        ("12.", .mm, .notANumber),
        (",5", .m, .notANumber),
        ("2 45", .m, .notANumber),
        ("1'23", .mm, .notANumber),
        ("2 m 45", .mm, .notANumber),
        ("1.234", .mm, .tooPrecise(.mm)),
        ("1.000", .mm, .tooPrecise(.mm)),
        ("1.234", .cm, .tooPrecise(.cm)),
        ("1.23456", .m, .tooPrecise(.m)),
        ("0", .mm, .zero),
        ("0,0", .mm, .zero),
        ("1000,1", .m, .tooLong),
        ("99999999999999999999", .mm, .tooLong),
    ])
    func refuses(text: String, unit: LengthUnit, expected: LengthParseError) {
        #expect(throws: expected) {
            try LengthParser.tenthsOfMillimetre(from: text, defaultUnit: unit)
        }
    }
}
