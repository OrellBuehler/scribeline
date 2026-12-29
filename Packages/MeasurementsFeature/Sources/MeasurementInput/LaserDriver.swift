public struct LaserReading: Equatable, Sendable {
    public enum Edge: Sendable {
        case front, back
    }

    public let tenthsOfMillimetre: Int
    public let edge: Edge?
    public let number: UInt16

    public init(tenthsOfMillimetre: Int, edge: Edge?, number: UInt16) {
        self.tenthsOfMillimetre = tenthsOfMillimetre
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
