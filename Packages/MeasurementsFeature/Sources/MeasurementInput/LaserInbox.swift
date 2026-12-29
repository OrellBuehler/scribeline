struct LaserInbox {
    private var lastNumber: UInt16?

    mutating func receive(_ bytes: [UInt8], using driver: any LaserDriver) -> LaserMessage {
        let message = driver.decode(bytes)
        if case .reading(let reading) = message {
            guard reading.number != lastNumber else { return .ignored }
            lastNumber = reading.number
        }
        return message
    }
}
