import Foundation

/// Saved devices, persisted locally as JSON in UserDefaults.
/// Last-seen time is recorded for every saved device; last-seen
/// location only when the caller supplies coordinates (Pro feature,
/// gated by the views).
@MainActor
final class SavedStore: ObservableObject {
    @Published private(set) var saved: [SavedDevice] = []

    private let defaultsKey = "savedDevices.v1"
    private var lastPersistedAt: [UUID: Date] = [:]

    init() {
        load()
    }

    func isSaved(_ id: UUID) -> Bool {
        saved.contains { $0.id == id }
    }

    func savedDevice(_ id: UUID) -> SavedDevice? {
        saved.first { $0.id == id }
    }

    func add(_ device: DiscoveredDevice, customName: String) {
        guard !isSaved(device.id) else { return }
        saved.append(SavedDevice(
            id: device.id,
            customName: customName,
            advertisedName: device.advertisedName,
            lastSeenDate: device.lastSeen,
            lastLatitude: nil,
            lastLongitude: nil,
            lastRSSI: device.rssi
        ))
        persist()
    }

    func remove(id: UUID) {
        saved.removeAll { $0.id == id }
        persist()
    }

    func rename(id: UUID, customName: String) {
        guard let index = saved.firstIndex(where: { $0.id == id }) else { return }
        saved[index].customName = customName
        persist()
    }

    /// Update last-seen info for saved devices that are currently in
    /// range. Throttled so UserDefaults is not written every second.
    func recordSightings(
        _ devices: [DiscoveredDevice],
        latitude: Double?,
        longitude: Double?
    ) {
        let now = Date()
        var changed = false
        for device in devices {
            guard let index = saved.firstIndex(where: { $0.id == device.id }) else { continue }
            if let last = lastPersistedAt[device.id], now.timeIntervalSince(last) < 10 {
                continue
            }
            saved[index].lastSeenDate = device.lastSeen
            saved[index].lastRSSI = device.rssi
            if let advertisedName = device.advertisedName, !advertisedName.isEmpty {
                saved[index].advertisedName = advertisedName
            }
            if let latitude, let longitude {
                saved[index].lastLatitude = latitude
                saved[index].lastLongitude = longitude
            }
            lastPersistedAt[device.id] = now
            changed = true
        }
        if changed {
            persist()
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([SavedDevice].self, from: data) else {
            return
        }
        saved = decoded
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}
