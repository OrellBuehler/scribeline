import Foundation
import Testing

@testable import MeasurementInput

@Suite struct LaserReportTests {
  let start = Date(timeIntervalSince1970: 0)

  @Test func countsRepeatedLines() {
    var report = LaserReport()
    #expect(report.isEmpty)
    report.add("connected", at: start)
    report.add("received C0 11 00 3A", at: start)
    report.add("received C0 11 00 3A", at: start + 2)
    #expect(report.text == """
      1970-01-01T00:00:00Z connected
      1970-01-01T00:00:00Z received C0 11 00 3A (2 times)
      """)
  }

  @Test func keepsTheNewestLines() {
    var report = LaserReport()
    for number in 0..<400 { report.add("line \(number)", at: start) }
    #expect(report.text.split(separator: "\n").count == 300)
    #expect(report.text.hasSuffix("line 399"))
  }
}
