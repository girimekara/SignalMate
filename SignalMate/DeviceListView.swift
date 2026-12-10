import SwiftUI
import Combine
import CoreBluetooth
import UIKit

struct DeviceListView: View {
    @EnvironmentObject private var scanner: BluetoothScanner
    @EnvironmentObject private var savedStore: SavedStore

    @State private var searchText = ""
    @State private var hideUnnamed = false
    @State private var now = Date()

    private let ticker = Timer.publish(every: 5, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Group {
                if scanner.state != .poweredOn {
                    bluetoothStateView
                } else if visibleDevices.isEmpty {
                    emptyView
                } else {
                    deviceList
                }
            }
            .navigationTitle("Nearby Devices")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if scanner.isScanning {
                        HStack(spacing: 6) {
                            ProgressView()
                            Text("Scanning")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: Text("Search devices"))
            .onReceive(ticker) { date in
                now = date
            }
        }
    }

    private var visibleDevices: [DiscoveredDevice] {
        scanner.sortedDevices.filter { device in
            if hideUnnamed && device.advertisedName == nil && !savedStore.isSaved(device.id) {
                return false
            }
            if searchText.isEmpty { return true }
            let name = DeviceNaming.displayName(for: device, savedStore: savedStore)
            return name.localizedCaseInsensitiveContains(searchText)
                || device.shortID.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var deviceList: some View {
        List {
            Section {
                Toggle("Hide unnamed devices", isOn: $hideUnnamed)
                Text("Signal strength is a rough guide. Walls, your body, and device orientation all affect it, so walk slowly and watch the trend.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section {
                ForEach(visibleDevices) { device in
                    NavigationLink {
                        DeviceDetailView(deviceID: device.id)
                    } label: {
                        DeviceRowView(device: device, now: now)
                    }
                }
            } header: {
                Text(String(localized: "\(visibleDevices.count) devices nearby"))
            }
        }
    }

    private var emptyView: some View {
        ContentUnavailableView {
            Label("No devices found yet", systemImage: "magnifyingglass")
        } description: {
            Text("Keep this screen open and move around slowly. Devices that are asleep, switched off, or charging may not send any signal — see Help for what can and cannot be found.")
        }
    }

    @ViewBuilder
    private var bluetoothStateView: some View {
        switch scanner.state {
        case .poweredOff:
            ContentUnavailableView {
                Label("Bluetooth is off", systemImage: "antenna.radiowaves.left.and.right")
            } description: {
                Text("Turn Bluetooth on in Settings or Control Center, then come back here.")
            } actions: {
                Button("Open Settings") { openSettings() }
            }
        case .unauthorized:
            ContentUnavailableView {
                Label("Bluetooth permission needed", systemImage: "lock.fill")
            } description: {
                Text("SignalMate needs Bluetooth permission to see nearby devices. You can allow it in Settings.")
            } actions: {
                Button("Open Settings") { openSettings() }
            }
        case .unsupported:
            ContentUnavailableView {
                Label("Bluetooth LE not supported", systemImage: "exclamationmark.triangle")
            } description: {
                Text("This device does not support Bluetooth Low Energy scanning.")
            }
        default:
            VStack(spacing: 12) {
                ProgressView()
                Text("Starting Bluetooth…")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

struct DeviceRowView: View {
    @EnvironmentObject private var savedStore: SavedStore
    let device: DiscoveredDevice
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(DeviceNaming.displayName(for: device, savedStore: savedStore))
                    .font(.headline)
                    .lineLimit(1)
                if savedStore.isSaved(device.id) {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                }
                if device.isConnected {
                    Text("Connected")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.2))
                        .clipShape(Capsule())
                }
                Spacer()
                Text("\(device.rssi) dBm")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            SignalMeterView(smoothedRSSI: device.smoothedRSSI)
            HStack {
                Text(ProximityBand.band(forSmoothedRSSI: device.smoothedRSSI).label)
                    .font(.footnote)
                Spacer()
                Text(String(localized: "Seen \(TimeText.relative(device.lastSeen, now: now))"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if device.advertisedName == nil {
                Text(String(localized: "ID \(device.shortID)"))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
