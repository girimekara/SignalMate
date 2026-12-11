import Foundation

/// One signal-strength reading.
struct RSSISample: Identifiable, Equatable {
    let id = UUID()
    let date: Date
    let rssi: Int
}

/// A Bluetooth device seen during this scanning session.
/// Identity is the CoreBluetooth peripheral identifier; iOS does not
/// expose MAC addresses, and some devices rotate their identifier.
struct DiscoveredDevice: Identifiable, Equatable {
    let id: UUID
    var advertisedName: String?
    var rssi: Int
    var smoothedRSSI: Double
    var lastSeen: Date
    var isConnected: Bool
    var history: [RSSISample]

    /// Short identifier shown when the device has no name, so several
    /// unnamed devices can still be told apart.
    var shortID: String {
        String(id.uuidString.prefix(8))
    }
}

/// A device the user saved, persisted across launches.
struct SavedDevice: Codable, Identifiable, Equatable {
    var id: UUID
    var customName: String
    var advertisedName: String?
    var lastSeenDate: Date?
    var lastLatitude: Double?
    var lastLongitude: Double?
    var lastRSSI: Int?

    var displayName: String {
        if !customName.isEmpty { return customName }
        if let advertisedName, !advertisedName.isEmpty { return advertisedName }
        return String(localized: "Unknown device")
    }
}

/// Honest proximity bands. RSSI is noisy (walls, bodies, orientation),
/// so the app never promises a distance in meters — only these bands.
enum ProximityBand {
    case veryClose
    case close
    case nearby
    case far
    case veryFar

    static func band(forSmoothedRSSI rssi: Double) -> ProximityBand {
        switch rssi {
        case -55.0...: return .veryClose
        case -65.0..<(-55.0): return .close
        case -75.0..<(-65.0): return .nearby
        case -85.0..<(-75.0): return .far
        default: return .veryFar
        }
    }

    var label: String {
        switch self {
        case .veryClose: return String(localized: "Very close")
        case .close: return String(localized: "Close by")
        case .nearby: return String(localized: "Not far")
        case .far: return String(localized: "Far")
        case .veryFar: return String(localized: "Very far / weak")
        }
    }

    /// 0...1 fill for the linear meter. -100 dBm -> 0, -40 dBm -> 1.
    static func meterFraction(forSmoothedRSSI rssi: Double) -> Double {
        min(1.0, max(0.0, (rssi + 100.0) / 60.0))
    }
}

/// Whether the signal is getting stronger or weaker, comparing the
/// latest smoothed value with the sample from a few seconds ago.
enum SignalTrend {
    case gettingCloser
    case gettingFarther
    case steady
    case unknown

    var label: String {
        switch self {
        case .gettingCloser: return String(localized: "Getting closer")
        case .gettingFarther: return String(localized: "Getting farther")
        case .steady: return String(localized: "Steady")
        case .unknown: return String(localized: "Measuring…")
        }
    }

    var systemImage: String {
        switch self {
        case .gettingCloser: return "arrow.up.right"
        case .gettingFarther: return "arrow.down.right"
        case .steady: return "arrow.right"
        case .unknown: return "ellipsis"
        }
    }
}

enum SignalMath {
    static func trend(history: [RSSISample], currentSmoothed: Double, now: Date) -> SignalTrend {
        // Compare against the newest sample that is at least 4 seconds old.
        guard let past = history.last(where: { now.timeIntervalSince($0.date) >= 4 }) else {
            return .unknown
        }
        let delta = currentSmoothed - Double(past.rssi)
        if delta >= 4 { return .gettingCloser }
        if delta <= -4 { return .gettingFarther }
        return .steady
    }

    /// Beep interval for the Geiger-style feedback: faster when closer.
    static func beepInterval(forSmoothedRSSI rssi: Double) -> TimeInterval {
        let fraction = ProximityBand.meterFraction(forSmoothedRSSI: rssi)
        // 1.6s at weakest, 0.18s at strongest.
        return 1.6 - fraction * 1.42
    }
}
