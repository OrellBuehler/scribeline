import Testing
@testable import MeasurementInput

@Suite struct BoschGLM5027Tests {
    let driver = BoschGLM5027()

    // Recorded from GLM 50 C and GLM 120 C lasers and published on b4x.com (thread 160011)
    // and in CaveSurvey issue 150.
    @Test(arguments: [
        ("C0551006080208E09CE93F000000000000000006", 18_251, LaserReading.Edge.back, UInt16(0x0802)),
        ("C05510060834081B0D003F0000000000000000F6", 5_002, .back, 0x0834),
        ("C0551006083A089DEF7F3F0000000000000000EA", 9_997, .back, 0x083A),
        ("C0551006083C0815FBBF3F0000000000000000A0", 14_998, .back, 0x083C),
        ("C055100608420831080040000000000000000068", 20_005, .back, 0x0842),
        ("C0551006087408B5A6E93F0000000000000000E4", 18_254, .back, 0x0874),
        ("C0551004086F08DA1BDC3F0000000000000000CC", 17_196, .front, 0x086F),
        ("C05510060854056F81043F0000000000000000EC", 5_176, .back, 0x0554),
    ])
    func readsPublishedRecordings(hex: String, length: Int, edge: LaserReading.Edge, number: UInt16) {
        #expect(driver.decode(bytes(hex)) == .reading(
            LaserReading(tenthsOfMillimetre: length, edge: edge, number: number)
        ))
    }

    @Test func leavesAnUnseenEdgeOpen() {
        var frame = bytes("C0551006080208E09CE93F000000000000000006")
        frame[3] = 0x05
        frame[19] = BoschGLM5027.checksum(frame.dropLast())
        #expect(driver.decode(frame) == .reading(
            LaserReading(tenthsOfMillimetre: 18_251, edge: nil, number: 0x0802)
        ))
    }

    @Test(arguments: [
        "C055100A086A00DCD7C13F4ED1C13FC6DCC13F3C",
        "C055101200DC0095ECB63F780B943F24289E3FDA",
        "C05510210079010000D040000000000000000012",
    ])
    func reportsOtherModes(hex: String) {
        #expect(driver.decode(bytes(hex)) == .otherMode)
    }

    @Test(arguments: [
        "C011003A",
        "00100200",
        "C0551002095305000000000000000000000000C2",
        "",
    ])
    func ignoresMessagesWithoutAMeasurement(hex: String) {
        #expect(driver.decode(bytes(hex)) == .ignored)
    }

    @Test(arguments: [
        "C0551006080208E09CE93E000000000000000006",
        "C0551006080208E09CE93F",
        "C05510",
    ])
    func reportsDamagedMeasurements(hex: String) {
        #expect(driver.decode(bytes(hex)) == .damaged)
    }

    @Test(arguments: [Float.nan, .infinity, -1, 0, 1000])
    func ignoresImpossibleLengths(metres: Float) {
        var frame = bytes("C0551006080208E09CE93F000000000000000006")
        withUnsafeBytes(of: metres.bitPattern.littleEndian) { frame.replaceSubrange(7...10, with: $0) }
        frame[19] = BoschGLM5027.checksum(frame.dropLast())
        #expect(driver.decode(frame) == .ignored)
    }

    @Test func startCommandHasAValidChecksum() {
        #expect(BoschGLM5027.checksum(driver.startCommand.dropLast()) == driver.startCommand.last)
    }

    private func bytes(_ hex: String) -> [UInt8] {
        let digits = Array(hex)
        return stride(from: 0, to: digits.count, by: 2).map { UInt8(String(digits[$0...$0 + 1]), radix: 16)! }
    }
}
