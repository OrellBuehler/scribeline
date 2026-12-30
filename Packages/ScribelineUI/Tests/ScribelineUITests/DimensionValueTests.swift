import Foundation
import ScribelineCore
import Testing

@testable import ScribelineUI

struct DimensionValueTests {
  private let german = Locale(identifier: "de_DE")

  private func value(_ millimeters: Double, _ source: MeasurementSource, unit: LengthUnit? = nil) -> DimensionValue {
    let measured = MeasuredLength(projectID: UUID(), length: .millimeters(millimeters), source: source)
    return DimensionValue(measured, unit: unit, locale: german)
  }

  @Test func confirmedLengthIsShownInMillimetersWithoutGrouping() {
    let value = value(4820, .laser)
    #expect(value.number == "4820")
    #expect(value.unit == "mm")
    #expect(value.isConfirmed)
  }

  @Test func confirmedLengthKeepsTenths() {
    #expect(value(862.5, .tape).number == "862,5")
  }

  @Test func estimatedLengthIsRoundedToCentimeters() {
    let value = value(2478.3, .scan)
    #expect(value.number == "2,48")
    #expect(value.unit == "m")
    #expect(!value.isConfirmed)
  }

  @Test func unknownSourceIsNotNamed() {
    #expect(value(2450, .scan).source == MeasurementSource.scan.name)
    #expect(value(2450, .other).source == nil)
    #expect(value(2450, .other).needsSourceLabel)
  }

  @Test func unitCanBeChosen() {
    #expect(value(2478.3, .scan, unit: .centimeters).number == "248")
    #expect(value(2478.3, .scan, unit: .millimeters).number == "2480")
    #expect(value(2478.3, .laser, unit: .centimeters).number == "247,83")
  }
}
