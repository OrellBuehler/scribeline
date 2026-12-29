import ScribelineStore
import Testing

@testable import MeasurementInput

private struct EchoDriver: LaserDriver {
  let name = "Echo"
  let serviceID = ""
  let characteristicID = ""
  let startCommand: [UInt8] = []

  func decode(_ bytes: [UInt8]) -> LaserMessage {
    guard bytes.count == 2 else { return .otherMode }
    return .reading(LaserReading(length: Length(tenthsOfMillimeter: Int(bytes[1])), edge: .back, number: UInt16(bytes[0])))
  }
}

@Suite struct LaserInboxTests {
  @Test func passesARepeatedMessageOnOnlyOnce() {
    var inbox = LaserInbox()
    let first = LaserReading(length: .millimeters(5), edge: .back, number: 1)
    let second = LaserReading(length: .millimeters(5), edge: .back, number: 2)
    #expect(inbox.receive([1, 50], using: EchoDriver()) == .reading(first))
    #expect(inbox.receive([1, 50], using: EchoDriver()) == .ignored)
    #expect(inbox.receive([], using: EchoDriver()) == .otherMode)
    #expect(inbox.receive([1, 50], using: EchoDriver()) == .ignored)
    #expect(inbox.receive([2, 50], using: EchoDriver()) == .reading(second))
  }

  @Test func acceptsANewLengthWhenTheCounterStartsAgain() {
    var inbox = LaserInbox()
    _ = inbox.receive([1, 50], using: EchoDriver())
    let next = LaserReading(length: .millimeters(6), edge: .back, number: 1)
    #expect(inbox.receive([1, 60], using: EchoDriver()) == .reading(next))
  }
}
