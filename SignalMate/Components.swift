import SwiftUI

/// Linear signal meter. Deliberately a plain horizontal bar that sits
/// in the layout — never an overlay covering other content, and with
/// a clear start and end (the replaced app's arc gauge blocked its
/// map and reviewers could not tell where it ended).
struct SignalMeterView: View {
    let smoothedRSSI: Double
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.25))
                Capsule()
                    .fill(meterColor)
                    .frame(width: geometry.size.width * ProximityBand.meterFraction(forSmoothedRSSI: smoothedRSSI))
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.25), value: smoothedRSSI)
    }

    private var meterColor: Color {
        switch ProximityBand.band(forSmoothedRSSI: smoothedRSSI) {
        case .veryClose: return .green
        case .close: return .mint
        case .nearby: return .yellow
        case .far: return .orange
        case .veryFar: return .red
        }
    }
}

enum TimeText {
    /// "2 minutes ago" style text in the user's locale.
    static func relative(_ date: Date, now: Date = Date()) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }

    static func dateTime(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}

/// Display name resolution shared by list and detail:
/// user's custom name, then advertised name, then "Unknown device".
enum DeviceNaming {
    @MainActor
    static func displayName(for device: DiscoveredDevice, savedStore: SavedStore) -> String {
        if let saved = savedStore.savedDevice(device.id), !saved.customName.isEmpty {
            return saved.customName
        }
        if let name = device.advertisedName, !name.isEmpty {
            return name
        }
        return String(localized: "Unknown device")
    }
}
