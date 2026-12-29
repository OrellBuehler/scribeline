#if canImport(CoreBluetooth)
import CoreBluetooth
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
    public private(set) var lastReading: LaserReading?
    public private(set) var readingCount = 0
    public private(set) var problem: Problem?

    private let drivers: [any LaserDriver]
    private var central: CBCentralManager?
    private var inbox = LaserInbox()
    private var wantsLaser = false

    private static let rememberedKey = "rememberedLaser"

    public init(drivers: [any LaserDriver] = [BoschGLM5027()]) {
        self.drivers = drivers
    }

    public func search() {
        wantsLaser = true
        if let central {
            startSearch(central)
        } else {
            central = CBCentralManager(delegate: self, queue: .main)
        }
    }

    public func resume() {
        guard state == .off, UserDefaults.standard.string(forKey: Self.rememberedKey) != nil else { return }
        search()
    }

    public func connect(_ laser: Laser) {
        guard let central else { return }
        central.stopScan()
        current = laser
        problem = nil
        state = .connecting
        laser.peripheral.delegate = self
        central.connect(laser.peripheral)
    }

    public func stopSearching() {
        guard state == .searching || state == .connecting else { return }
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
        switch central.state {
        case .poweredOn:
            guard current == nil else { return }
            found = []
            problem = nil
            state = .searching
            central.scanForPeripherals(withServices: drivers.map { CBUUID(string: $0.serviceID) })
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
        guard peripheral.identifier == current?.id else { return }
        current = nil
        wantsLaser = false
        state = .incompatible
        central?.cancelPeripheralConnection(peripheral)
    }

    func receive(_ bytes: [UInt8], using driver: any LaserDriver) {
        switch inbox.receive(bytes, using: driver) {
        case .reading(let reading):
            problem = nil
            lastReading = reading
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
        if central.state != .poweredOn {
            current = nil
            found = []
        }
        startSearch(central)
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard state == .searching,
              !found.contains(where: { $0.id == peripheral.identifier }),
              let driver = drivers.first(where: { services.contains(CBUUID(string: $0.serviceID)) })
        else { return }

        let laser = Laser(
            id: peripheral.identifier,
            name: peripheral.name ?? driver.name,
            driver: driver,
            peripheral: peripheral
        )
        found.append(laser)
        if UserDefaults.standard.string(forKey: Self.rememberedKey) == laser.id.uuidString {
            connect(laser)
        }
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard let current, current.id == peripheral.identifier else { return }
        inbox = LaserInbox()
        state = .connecting
        peripheral.discoverServices([CBUUID(string: current.driver.serviceID)])
    }

    public func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        waitForReturn(of: peripheral, central)
    }

    public func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        waitForReturn(of: peripheral, central)
    }

    private func waitForReturn(of peripheral: CBPeripheral, _ central: CBCentralManager) {
        guard peripheral.identifier == current?.id else { return }
        state = .asleep
        central.connect(peripheral)
    }
}

extension LaserConnection: @preconcurrency CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let driver = current?.driver,
              let service = peripheral.services?.first(where: { $0.uuid == CBUUID(string: driver.serviceID) })
        else { return giveUp(on: peripheral) }
        peripheral.discoverCharacteristics([CBUUID(string: driver.characteristicID)], for: service)
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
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
        guard let current, error == nil, characteristic.isNotifying else { return giveUp(on: peripheral) }
        peripheral.writeValue(
            Data(current.driver.startCommand),
            for: characteristic,
            type: characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        )
        UserDefaults.standard.set(current.id.uuidString, forKey: Self.rememberedKey)
        state = .ready
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard let driver = current?.driver, let value = characteristic.value else { return }
        receive([UInt8](value), using: driver)
    }

    public func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if error != nil { giveUp(on: peripheral) }
    }
}
#endif
