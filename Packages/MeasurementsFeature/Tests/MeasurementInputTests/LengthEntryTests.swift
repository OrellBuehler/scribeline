import Testing
@testable import MeasurementInput

@Suite struct LengthEntryTests {
    let reading = LaserReading(tenthsOfMillimetre: 18_251, edge: .back, number: 1)

    @Test func laserValueFillsTheFieldAndFollowsTheUnit() {
        var entry = LengthEntry(unit: .mm, decimalSeparator: ",")
        entry.take(reading)
        #expect(entry.text == "1825,1")
        entry.unit = .m
        #expect(entry.text == "1,8251")
        #expect(entry.reading == reading)
        #expect(entry.result == .success(18_251))
    }

    @Test func editingALaserValueByHandMakesItATypedOne() {
        var entry = LengthEntry(unit: .mm, decimalSeparator: ".")
        entry.take(reading)
        entry.text = "1825.1"
        #expect(entry.reading == reading)
        entry.text = "1825"
        #expect(entry.reading == nil)
        #expect(entry.result == .success(18_250))
    }

    @Test func typedDigitsStayWhenTheUnitChanges() {
        var entry = LengthEntry(unit: .mm, decimalSeparator: ".")
        entry.text = "2.45"
        #expect(entry.result == .failure(.tooPrecise(.mm)))
        entry.unit = .m
        #expect(entry.text == "2.45")
        #expect(entry.result == .success(24_500))
    }

    @Test(arguments: LengthUnit.allCases, [1, 10, 105, 9_999, 10_000, 10_001, 24_500, 10_000_000])
    func writtenLengthsReadBackTheSame(unit: LengthUnit, length: Int) {
        for separator in [".", ","] {
            #expect(LengthEntry(tenthsOfMillimetre: length, unit: unit, decimalSeparator: separator).result == .success(length))
        }
    }
}
