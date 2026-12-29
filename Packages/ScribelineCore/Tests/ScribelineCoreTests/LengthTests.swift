import Foundation
import Testing

@testable import ScribelineCore

@Suite struct LengthTests {
  @Test func storesTenthsOfMillimeter() {
    #expect(Length.millimeters(2350.4).tenthsOfMillimeter == 23504)
    #expect(Length.centimeters(235.04) == .millimeters(2350.4))
    #expect(Length.meters(2.3504) == .millimeters(2350.4))
    #expect(Length.millimeters(0.26) == Length(tenthsOfMillimeter: 3))
  }

  @Test func rejectsBrokenSensorValues() {
    #expect(Length(checking: .nan, in: .meters) == nil)
    #expect(Length(checking: .infinity, in: .meters) == nil)
    #expect(Length(checking: 1e300, in: .meters) == nil)
    #expect(Length(checking: 1.5, in: .meters) == .meters(1.5))
  }

  @Test(arguments: [
    ("2350", 23500), ("2350.4", 23504), ("2350,4", 23504), ("2'350", 23500), ("2’350.4", 23504),
    ("2.35 m", 23500), ("2,35m", 23500), ("235cm", 23500), ("2350 mm", 23500), (" 12 ", 120),
    ("1,234.5", 12345), ("1.234,5", 12345), (".5", 5),
  ])
  func parses(text: String, tenths: Int) {
    #expect(Length(parsing: text, defaultUnit: .millimeters) == Length(tenthsOfMillimeter: tenths))
  }

  @Test(arguments: ["", "abc", "-5", "1.2.3", "m", ".", "1e5", "2m35", "٣"])
  func rejects(text: String) {
    #expect(Length(parsing: text, defaultUnit: .millimeters) == nil)
  }

  @Test func formats() {
    let swiss = Locale(identifier: "de_CH")
    #expect(Length.millimeters(850).formatted(.millimeters, locale: swiss) == "850\u{00A0}mm")
    #expect(Length.millimeters(850.5).formatted(.millimeters, locale: swiss) == "850.5\u{00A0}mm")
    #expect(Length.millimeters(850).formatted(.meters, locale: swiss) == "0.85\u{00A0}m")
    #expect(Length.millimeters(850).formatted(.meters, locale: Locale(identifier: "de_DE")) == "0,85\u{00A0}m")
  }

  @Test func encodesAsPlainNumber() throws {
    let data = try JSONEncoder().encode([Length.millimeters(12.3)])
    #expect(String(decoding: data, as: UTF8.self) == "[123]")
  }
}
