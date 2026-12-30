import ScribelineStore

public struct LaserReading: Equatable, Sendable {
  public let length: Length
  public let edge: MeasuringEdge
  public let number: UInt16

  public init(length: Length, edge: MeasuringEdge, number: UInt16) {
    self.length = length
    self.edge = edge
    self.number = number
  }
}

public enum LaserMessage: Equatable, Sendable {
  case reading(LaserReading)
  case otherMode
  case ignored
  case damaged
}

public protocol LaserDriver: Sendable {
  var name: String { get }
  var serviceID: String { get }
  var characteristicID: String { get }
  var startCommand: [UInt8] { get }

  func decode(_ bytes: [UInt8]) -> LaserMessage
}
