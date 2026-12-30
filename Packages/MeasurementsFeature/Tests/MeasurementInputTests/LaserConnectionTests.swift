#if canImport(CoreBluetooth)
import ScribelineStore
import Testing

@testable import MeasurementInput

@MainActor
@Suite struct LaserConnectionTests {
  let driver = BoschGLM5027()
  let backEdge = bytes("C0551006087408B5A6E93F0000000000000000E4")
  let frontEdge = bytes("C0551004086F08DA1BDC3F0000000000000000CC")
  let continuous = bytes("C055100A086A00DCD7C13F4ED1C13FC6DCC13F3C")

  @Test func countsEveryMeasurementOnce() {
    let laser = LaserConnection()
    laser.receive(backEdge, using: driver)
    laser.receive(backEdge, using: driver)
    #expect(laser.readingCount == 1)
    #expect(laser.lastValue?.length == .meters(1.8254))
    laser.receive(frontEdge, using: driver)
    #expect(laser.readingCount == 2)
    #expect(laser.lastValue?.edge == .front)
    #expect(laser.report.text.contains("C0 55 10 04 08 6F 08 DA 1B DC 3F"))
  }

  @Test func explainsAnotherModeUntilTheNextMeasurement() {
    let laser = LaserConnection()
    laser.receive(continuous, using: driver)
    #expect(laser.problem == .otherMode)
    #expect(laser.readingCount == 0)
    laser.receive(backEdge, using: driver)
    #expect(laser.problem == nil)
  }
}
#endif
