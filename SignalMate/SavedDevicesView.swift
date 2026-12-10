import SwiftUI
import Combine

struct SavedDevicesView: View {
    @EnvironmentObject private var store: StoreManager
    @EnvironmentObject private var scanner: BluetoothScanner
    @EnvironmentObject private var savedStore: SavedStore

    @State private var showPaywall = false
    @State private var now = Date()

    private let ticker = Timer.publish(every: 5, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Group {
                if savedStore.saved.isEmpty {
                    ContentUnavailableView {
                        Label("No saved devices", systemImage: "star")
                    } description: {
                        Text("Save the devices you lose most often — earbuds, a stylus, a tracker. SignalMate remembers when (and with Pro, where) it last heard each one.")
                    }
                } else {
                    savedList
                }
            }
            .navigationTitle("Saved Devices")
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
            .onReceive(ticker) { date in
                now = date
            }
        }
    }

    private var savedList: some View {
        List {
            Section {
                ForEach(savedStore.saved) { saved in
                    NavigationLink {
                        DeviceDetailView(deviceID: saved.id)
                    } label: {
                        savedRow(saved)
                    }
                }
                .onDelete { offsets in
                    let ids = offsets.map { savedStore.saved[$0].id }
                    for id in ids {
                        savedStore.remove(id: id)
                    }
                }
            } header: {
                if let limit = UnlockLimits.savedDeviceLimit(isPro: store.isPro) {
                    Text(String(localized: "\(savedStore.saved.count) of \(limit) saved (free plan)"))
                } else {
                    Text(String(localized: "\(savedStore.saved.count) saved"))
                }
            }

            if !store.isPro {
                Section {
                    Button {
                        showPaywall = true
                    } label: {
                        Label("Save unlimited devices with Pro", systemImage: "star.fill")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func savedRow(_ saved: SavedDevice) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(saved.displayName)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                if let live = scanner.device(id: saved.id) {
                    Text("\(live.rssi) dBm")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            if let live = scanner.device(id: saved.id) {
                SignalMeterView(smoothedRSSI: live.smoothedRSSI)
                Text(ProximityBand.band(forSmoothedRSSI: live.smoothedRSSI).label)
                    .font(.footnote)
                    .foregroundStyle(.green)
            } else if let lastSeen = saved.lastSeenDate {
                Text(String(localized: "Not in range — last seen \(TimeText.relative(lastSeen, now: now))"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if store.isPro, saved.lastLatitude != nil {
                    Label("Last-seen place recorded", systemImage: "mappin.and.ellipse")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Not seen yet")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
