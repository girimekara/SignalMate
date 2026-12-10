import Foundation
import CoreBluetooth

/// Scans for nearby Bluetooth LE devices and tracks their signal
/// strength. Every advertising device is reported, named or not —
/// filtering devices out of the list was a core complaint about the
/// app this replaces.
///
/// Saved devices that are already connected (e.g. shown as connected
/// in iOS Settings) are checked directly and their RSSI is read from
/// the connection, instead of wrongly reporting them as disconnected.
@MainActor
final class BluetoothScanner: NSObject, ObservableObject {
    @Published private(set) var state: CBManagerState = .unknown
    @Published private(set) var devices: [UUID: DiscoveredDevice] = [:]
    @Published private(set) var isScanning = false

    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var savedIDs: [UUID] = []
    private var pruneTimer: Timer?
    private var connectedPollTimer: Timer?

    /// Devices not seen for this long drop out of the Nearby list
    /// (saved devices keep their last-seen record in SavedStore).
    private let staleInterval: TimeInterval = 45

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
        pruneTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pruneStaleDevices() }
        }
        connectedPollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollConnectedPeripherals() }
        }
    }

    deinit {
        pruneTimer?.invalidate()
        connectedPollTimer?.invalidate()
    }

    /// Devices sorted by signal strength, strongest first.
    var sortedDevices: [DiscoveredDevice] {
        devices.values.sorted { $0.smoothedRSSI > $1.smoothedRSSI }
    }

    func device(id: UUID) -> DiscoveredDevice? {
        devices[id]
    }

    /// Tell the scanner which devices are saved, so connected ones can
    /// be checked directly even if they are not advertising.
    func setSavedIDs(_ ids: [UUID]) {
        savedIDs = ids
        refreshSavedPeripherals()
    }

    func startScanning() {
        guard let central, central.state == .poweredOn, !isScanning else { return }
        // Allow duplicates so RSSI updates keep arriving for the meter.
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        isScanning = true
        refreshSavedPeripherals()
    }

    func stopScanning() {
        central?.stopScan()
        isScanning = false
    }

    // MARK: - Internal

    private func handleStateChange(_ newState: CBManagerState) {
        state = newState
        if newState == .poweredOn {
            startScanning()
        } else {
            isScanning = false
            if newState == .poweredOff || newState == .unauthorized || newState == .unsupported {
                devices.removeAll()
            }
        }
    }

    private func refreshSavedPeripherals() {
        guard let central, central.state == .poweredOn, !savedIDs.isEmpty else { return }
        let found = central.retrievePeripherals(withIdentifiers: savedIDs)
        for peripheral in found {
            peripherals[peripheral.identifier] = peripheral
            peripheral.delegate = self
            if peripheral.state == .connected {
                peripheral.readRSSI()
            }
        }
    }

    private func pollConnectedPeripherals() {
        for id in savedIDs {
            guard let peripheral = peripherals[id] else { continue }
            if peripheral.state == .connected {
                peripheral.readRSSI()
            } else if devices[id]?.isConnected == true {
                devices[id]?.isConnected = false
            }
        }
    }

    private func record(id: UUID, name: String?, rssi: Int, connected: Bool) {
        // RSSI 127 means "not available" in CoreBluetooth.
        guard rssi != 127, rssi < 0 else { return }
        let now = Date()
        if var existing = devices[id] {
            existing.rssi = rssi
            existing.smoothedRSSI = existing.smoothedRSSI * 0.65 + Double(rssi) * 0.35
            existing.lastSeen = now
            existing.isConnected = connected || existing.isConnected
            if let name, !name.isEmpty {
                existing.advertisedName = name
            }
            if let last = existing.history.last {
                if now.timeIntervalSince(last.date) >= 1 {
                    existing.history.append(RSSISample(date: now, rssi: rssi))
                }
            } else {
                existing.history.append(RSSISample(date: now, rssi: rssi))
            }
            if existing.history.count > 120 {
                existing.history.removeFirst(existing.history.count - 120)
            }
            devices[id] = existing
        } else {
            devices[id] = DiscoveredDevice(
                id: id,
                advertisedName: (name?.isEmpty == false) ? name : nil,
                rssi: rssi,
                smoothedRSSI: Double(rssi),
                lastSeen: now,
                isConnected: connected,
                history: [RSSISample(date: now, rssi: rssi)]
            )
        }
    }

    private func pruneStaleDevices() {
        let cutoff = Date().addingTimeInterval(-staleInterval)
        let stale = devices.values.filter { $0.lastSeen < cutoff && !$0.isConnected }
        for device in stale {
            devices.removeValue(forKey: device.id)
        }
    }
}

extension BluetoothScanner: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let newState = central.state
        Task { @MainActor in self.handleStateChange(newState) }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let id = peripheral.identifier
        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = advertisedName ?? peripheral.name
        let rssi = RSSI.intValue
        let connected = peripheral.state == .connected
        Task { @MainActor in
            self.peripherals[id] = peripheral
            self.record(id: id, name: name, rssi: rssi, connected: connected)
        }
    }
}

extension BluetoothScanner: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard error == nil else { return }
        let id = peripheral.identifier
        let name = peripheral.name
        let rssi = RSSI.intValue
        Task { @MainActor in
            self.record(id: id, name: name, rssi: rssi, connected: true)
        }
    }
}
