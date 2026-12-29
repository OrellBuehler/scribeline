// Experimental: built from hobbyist projects and published recordings, never run against a real laser.
public struct BoschGLM5027: LaserDriver {
    public let name = "Bosch GLM 50-27 C / CG"
    public let serviceID = "02A6C0D0-0451-4000-B000-FB3210111989"
    public let characteristicID = "02A6C0D1-0451-4000-B000-FB3210111989"
    public let startCommand: [UInt8] = [0xC0, 0x55, 0x02, 0x01, 0x00, 0x1A]

    public init() {}

    public func decode(_ bytes: [UInt8]) -> LaserMessage {
        guard bytes.starts(with: [0xC0, 0x55, 0x10]) else { return .ignored }
        guard bytes.count == 20, Self.checksum(bytes.dropLast()) == bytes[19] else { return .damaged }

        // Byte 3 holds the mode in its upper six bits and the measuring edge in its lower two.
        switch bytes[3] >> 2 {
        case 0: return .ignored
        case 1: break
        default: return .otherMode
        }

        let bits = bytes[7...10].reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        let metres = Float(bitPattern: bits)
        guard metres > 0, metres < 1000 else { return .ignored }

        let edge: LaserReading.Edge? = switch bytes[3] & 0b11 {
        case 0: .front
        case 2: .back
        default: nil
        }
        return .reading(LaserReading(
            tenthsOfMillimetre: Int((Double(metres) * 10_000).rounded()),
            edge: edge,
            number: UInt16(bytes[5]) | UInt16(bytes[6]) << 8
        ))
    }

    static func checksum(_ bytes: some Sequence<UInt8>) -> UInt8 {
        bytes.reduce(0xAA) { crc, byte in
            (0..<8).reduce(crc ^ byte) { value, _ in
                value & 0x80 == 0 ? value << 1 : value << 1 ^ 0xA6
            }
        }
    }
}
