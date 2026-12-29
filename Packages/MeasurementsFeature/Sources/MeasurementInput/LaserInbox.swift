struct LaserInbox {
  private var last: LaserReading?

  mutating func receive(_ bytes: [UInt8], using driver: any LaserDriver) -> LaserMessage {
    let message = driver.decode(bytes)
    if case .reading(let reading) = message {
      guard reading != last else { return .ignored }
      last = reading
    }
    return message
  }
}
