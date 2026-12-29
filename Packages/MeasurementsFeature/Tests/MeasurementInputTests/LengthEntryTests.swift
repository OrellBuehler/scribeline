import Foundation
import ScribelineStore
import Testing

@testable import MeasurementInput

@Suite struct LengthEntryTests {
  let swiss = Locale(identifier: "de_CH")
  let german = Locale(identifier: "de_DE")
  let value = LengthEntry.LaserValue(length: .millimeters(1825.1), edge: .back, deviceName: "GLM")

  @Test func laserValueFillsTheFieldAndFollowsTheUnit() {
    var entry = LengthEntry(unit: .millimeters, locale: german)
    entry.take(value)
    #expect(entry.text == "1825,1")
    entry.unit = .meters
    #expect(entry.text == "1,8251")
    #expect(entry.laserValue == value)
    #expect(entry.result == .success(.millimeters(1825.1)))
  }

  @Test func editingALaserValueByHandMakesItATypedOne() {
    var entry = LengthEntry(unit: .millimeters, locale: swiss)
    entry.take(value)
    entry.text = "1825.1"
    #expect(entry.laserValue == value)
    entry.text = "1825"
    #expect(entry.laserValue == nil)
    #expect(entry.result == .success(.millimeters(1825)))
  }

  @Test func typedDigitsStayWhenTheUnitChanges() {
    var entry = LengthEntry(unit: .millimeters, locale: swiss)
    entry.text = "2.45"
    entry.unit = .meters
    #expect(entry.text == "2.45")
    #expect(entry.result == .success(.meters(2.45)))
  }

  @Test func aPrefilledLengthFollowsTheUnitUntilItIsEdited() {
    var entry = LengthEntry(.millimeters(600), unit: .millimeters, locale: swiss)
    entry.unit = .centimeters
    #expect(entry.text == "60")
    #expect(entry.result == .success(.millimeters(600)))
    entry.text = "61"
    entry.unit = .meters
    #expect(entry.text == "61")
    #expect(entry.result == .success(.meters(61)))
  }

  @Test(arguments: [
    ("", LengthEntry.Problem.empty), ("  ", .empty), ("abc", .unreadable), ("-5", .unreadable),
    ("1.234", .unreadable), ("1.000", .unreadable), ("0", .outOfRange), ("1000001", .outOfRange),
  ])
  func explainsWhyAValueIsRefused(text: String, problem: LengthEntry.Problem) {
    var entry = LengthEntry(unit: .millimeters, locale: swiss)
    entry.text = text
    #expect(entry.result == .failure(problem))
  }

  @Test(arguments: LengthUnit.allCases, [1, 10, 105, 9_999, 10_000, 10_001, 24_500, 10_000_000])
  func writtenLengthsReadBackTheSame(unit: LengthUnit, tenths: Int) {
    let length = Length(tenthsOfMillimeter: tenths)
    for locale in [swiss, german] {
      #expect(LengthEntry(length, unit: unit, locale: locale).result == .success(length))
    }
  }
}
