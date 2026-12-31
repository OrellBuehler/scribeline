#if canImport(CoreBluetooth)
import CoreBluetooth
import Diagnostics
import Observation

@MainActor
@Observable
public final class LaserConnection: NSObject {
  public enum State: Equatable, Sendable {
    case off
    case bluetoothOff
    case notAllowed
    case notSupported
    case searching
    case connecting
    case ready
    case asleep
    case incompatible
  }

  public enum Problem: Equatable, Sendable {
    case otherMode
    case damaged
  }

  public struct Laser: Identifiable {
    public let id: UUID
    public let name: String
    let driver: any LaserDriver
    let peripheral: CBPeripheral
  }

  public private(set) var state = State.off
  public private(set) var found: [Laser] = []
  public private(set) var current: Laser?
  public private(set) var lastValue: LengthEntry.LaserValue?
  public private(set) var readingCount = 0
  public private(set) var problem: Problem?
  public private(set) var report = LaserReport()

  private let drivers: [any LaserDriver]
  private var central: CBCentralManager?
  private var inbox = LaserInbox()
  private var inboxOwner: UUID?
  private var wantsLaser = false
  private var picksRemembered = false

  private static let rememberedKey = "rememberedLaser"
  private static let otherBoschService = CBUUID(string: "FDE8")

  public static let shared = LaserConnection()

  public init(drivers: [any LaserDriver] = [BoschGLM5027()]) {
    self.drivers = drivers
  }

  public func search() {
    if current == nil { picksRemembered = false }
    start()
  }

  public func resume() {
    problem = nil
    guard state == .off, UserDefaults.standard.string(forKey: Self.rememberedKey) != nil else { return }
    picksRemembered = true
    start()
  }

  private func start() {
    wantsLaser = true
    if let central {
      startSearch(central)
    } else {
      central = CBCentralManager(delegate: self, queue: .main)
    }
  }

  public func connect(_ laser: Laser) {
    guard let central else { return }
    note("connecting to \(laser.name)")
    central.stopScan()
    current = laser
    problem = nil
    state = .connecting
    laser.peripheral.delegate = self
    central.connect(laser.peripheral)
  }

  public func stopSearching() {
    guard state != .ready, state != .asleep || !picksRemembered else { return }
    end()
  }

  public func disconnect() {
    UserDefaults.standard.removeObject(forKey: Self.rememberedKey)
    end()
  }

  private func end() {
    wantsLaser = false
    central?.stopScan()
    if let peripheral = current?.peripheral {
      central?.cancelPeripheralConnection(peripheral)
    }
    current = nil
    found = []
    problem = nil
    state = .off
  }

  private func startSearch(_ central: CBCentralManager) {
    note("bluetooth state \(central.state.rawValue)")
    switch central.state {
    case .poweredOn:
      if let current {
        if state == .bluetoothOff { waitForReturn(of: current.peripheral, central) }
        return
      }
      found = []
      problem = nil
      state = .searching
      note("searching")
      central.scanForPeripherals(
        withServices: drivers.map { CBUUID(string: $0.serviceID) } + [Self.otherBoschService]
      )
    case .poweredOff:
      state = .bluetoothOff
    case .unauthorized:
      state = .notAllowed
    case .unsupported:
      state = .notSupported
    default:
      state = .searching
    }
  }

  private func giveUp(on peripheral: CBPeripheral) {
    guard peripheral.identifier == current?.id, peripheral.state == .connected else { return }
    Log.laser.error("this laser can't be used")
    UserDefaults.standard.removeObject(forKey: Self.rememberedKey)
    current = nil
    wantsLaser = false
    state = .incompatible
    central?.cancelPeripheralConnection(peripheral)
  }

  private func note(_ event: String, _ error: (any Error)? = nil) {
    report.add(error.map { "\(event), error: \($0.localizedDescription)" } ?? event)
    if let error { Log.laser.warning(event, error) } else { Log.laser.debug(event) }
  }

  func receive(_ bytes: [UInt8], using driver: any LaserDriver) {
    let message = inbox.receive(bytes, using: driver)
    note("received \(bytes.map { String(format: "%02X", $0) }.joined(separator: " ")), \(message)")
    switch message {
    case .reading(let reading):
      problem = nil
      lastValue = LengthEntry.LaserValue(length: reading.length, edge: reading.edge, deviceName: current?.name)
      readingCount += 1
    case .otherMode:
      problem = .otherMode
    case .damaged:
      problem = .damaged
    case .ignored:
      break
    }
  }
}

extension LaserConnection: @preconcurrency CBCentralManagerDelegate {
  public func centralManagerDidUpdateState(_ central: CBCentralManager) {
    guard wantsLaser else { return }
    if central.state != .poweredOn { found = [] }
    if central.state != .poweredOn, central.state != .poweredOff { current = nil }
    startSearch(central)
  }

  public func centralManager(
    _ central: CBCentralManager,
    didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any],
    rssi RSSI: NSNumber
  ) {
    let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
    guard state == .searching, !found.contains(where: { $0.id == peripheral.identifier }) else { return }
    note("found \(peripheral.name ?? "a device without a name"), services \(services.map(\.uuidString))")
    guard let driver = drivers.first(where: { services.contains(CBUUID(string: $0.serviceID)) }) else { return }

    let laser = Laser(
      id: peripheral.identifier,
      name: peripheral.name ?? driver.name,
      driver: driver,
      peripheral: peripheral
    )
    found.append(laser)
    if picksRemembered, UserDefaults.standard.string(forKey: Self.rememberedKey) == laser.id.uuidString {
      connect(laser)
    }
  }

  public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
    guard let current, current.id == peripheral.identifier else { return }
    note("connected to \(current.name)")
    if inboxOwner != current.id {
      inbox = LaserInbox()
      inboxOwner = current.id
    }
    state = .connecting
    peripheral.discoverServices(nil)
  }

  public func centralManager(
    _ central: CBCentralManager,
    didFailToConnect peripheral: CBPeripheral,
    error: Error?
  ) {
    note("connection failed", error)
    waitForReturn(of: peripheral, central)
  }

  public func centralManager(
    _ central: CBCentralManager,
    didDisconnectPeripheral peripheral: CBPeripheral,
    error: Error?
  ) {
    note("disconnected", error)
    waitForReturn(of: peripheral, central)
  }

  private func waitForReturn(of peripheral: CBPeripheral, _ central: CBCentralManager) {
    guard peripheral.identifier == current?.id, central.state == .poweredOn else { return }
    state = .asleep
    central.connect(peripheral)
  }
}

extension LaserConnection: @preconcurrency CBPeripheralDelegate {
  public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
    note("services \((peripheral.services ?? []).map(\.uuid.uuidString))", error)
    guard let driver = current?.driver,
       let service = peripheral.services?.first(where: { $0.uuid == CBUUID(string: driver.serviceID) })
    else { return giveUp(on: peripheral) }
    peripheral.discoverCharacteristics(nil, for: service)
  }

  public func peripheral(
    _ peripheral: CBPeripheral,
    didDiscoverCharacteristicsFor service: CBService,
    error: Error?
  ) {
    let found = (service.characteristics ?? []).map { "\($0.uuid.uuidString) properties \($0.properties.rawValue)" }
    note("characteristics \(found)", error)
    guard let driver = current?.driver,
       let characteristic = service.characteristics?.first(where: {
         $0.uuid == CBUUID(string: driver.characteristicID)
       })
    else { return giveUp(on: peripheral) }
    peripheral.setNotifyValue(true, for: characteristic)
  }

  public func peripheral(
    _ peripheral: CBPeripheral,
    didUpdateNotificationStateFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    note("notifications \(characteristic.isNotifying ? "on" : "off")", error)
    guard let current, error == nil, characteristic.isNotifying else { return giveUp(on: peripheral) }
    peripheral.writeValue(
      Data(current.driver.startCommand),
      for: characteristic,
      type: characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
    )
    note("start command sent")
    UserDefaults.standard.set(current.id.uuidString, forKey: Self.rememberedKey)
    picksRemembered = true
    state = .ready
  }

  public func peripheral(
    _ peripheral: CBPeripheral,
    didUpdateValueFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    guard let driver = current?.driver, error == nil, let value = characteristic.value else {
      return note("no value", error)
    }
    receive([UInt8](value), using: driver)
  }

  public func peripheral(
    _ peripheral: CBPeripheral,
    didWriteValueFor characteristic: CBCharacteristic,
    error: Error?
  ) {
    note("start command written", error)
    if error != nil { giveUp(on: peripheral) }
  }
}
#endif
