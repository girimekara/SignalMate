import SwiftUI
import Combine
import Charts
import MapKit

struct DeviceDetailView: View {
    @EnvironmentObject private var store: StoreManager
    @EnvironmentObject private var scanner: BluetoothScanner
    @EnvironmentObject private var savedStore: SavedStore
    @EnvironmentObject private var location: LocationProvider

    let deviceID: UUID

    @State private var lastKnown: DiscoveredDevice?
    @State private var nameText = ""
    @State private var feedbackOn = false
    @State private var feedback: FeedbackPlayer?
    @State private var beepTask: Task<Void, Never>?
    @State private var showPaywall = false
    @State private var now = Date()

    private let ticker = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    private var device: DiscoveredDevice? {
        scanner.device(id: deviceID) ?? lastKnown
    }

    private var isInRange: Bool {
        scanner.device(id: deviceID) != nil
    }

    var body: some View {
        Group {
            if let device {
                detailList(device)
            } else {
                ContentUnavailableView {
                    Label("Out of range", systemImage: "antenna.radiowaves.left.and.right")
                } description: {
                    Text("This device is no longer sending a signal SignalMate can hear. It may have gone to sleep, been switched off, or moved out of range.")
                }
            }
        }
        .navigationTitle(device.map { DeviceNaming.displayName(for: $0, savedStore: savedStore) } ?? String(localized: "Device"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
        .onAppear {
            lastKnown = scanner.device(id: deviceID)
            nameText = savedStore.savedDevice(deviceID)?.customName ?? ""
        }
        .onChange(of: scanner.devices) { _, _ in
            if let current = scanner.device(id: deviceID) {
                lastKnown = current
            }
        }
        .onReceive(ticker) { date in
            now = date
        }
        .onDisappear {
            stopFeedback()
        }
    }

    @ViewBuilder
    private func detailList(_ device: DiscoveredDevice) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(ProximityBand.band(forSmoothedRSSI: device.smoothedRSSI).label)
                            .font(.title2.bold())
                        Spacer()
                        Text("\(device.rssi) dBm")
                            .font(.title3.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    SignalMeterView(smoothedRSSI: device.smoothedRSSI, height: 16)
                    HStack {
                        Label(
                            SignalMath.trend(history: device.history, currentSmoothed: device.smoothedRSSI, now: now).label,
                            systemImage: SignalMath.trend(history: device.history, currentSmoothed: device.smoothedRSSI, now: now).systemImage
                        )
                        .font(.subheadline)
                        Spacer()
                        if device.isConnected {
                            Text("Connected")
                                .font(.caption.bold())
                                .foregroundStyle(.green)
                        } else if !isInRange {
                            Text("Out of range")
                                .font(.caption.bold())
                                .foregroundStyle(.red)
                        }
                    }
                    Text("This is a rough guide, not a distance. Walk slowly, pause, and watch whether the signal gets stronger or weaker.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section {
                Toggle("Beep and vibrate as you get closer", isOn: feedbackBinding)
                if !store.isPro {
                    Label("Pro feature", systemImage: "lock.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Search feedback")
            }

            Section {
                if device.history.count >= 2 {
                    Chart(device.history) { sample in
                        LineMark(
                            x: .value("Time", sample.date),
                            y: .value("dBm", sample.rssi)
                        )
                        .foregroundStyle(Color.accentColor)
                    }
                    .chartYScale(domain: -100...(-30))
                    .frame(height: 140)
                } else {
                    Text("Collecting signal history…")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Signal history")
            }

            Section {
                LabeledContent("Last seen", value: TimeText.relative(device.lastSeen, now: now))
                LabeledContent("Device ID", value: device.shortID)
                if let advertisedName = device.advertisedName {
                    LabeledContent("Broadcast name", value: advertisedName)
                }
            } header: {
                Text("Details")
            }

            saveSection(device)
            lastSeenPlaceSection
        }
    }

    @ViewBuilder
    private func saveSection(_ device: DiscoveredDevice) -> some View {
        Section {
            if savedStore.isSaved(device.id) {
                HStack {
                    TextField("Name this device", text: $nameText)
                        .textInputAutocapitalization(.words)
                    Button("Save name") {
                        savedStore.rename(id: device.id, customName: nameText.trimmingCharacters(in: .whitespaces))
                    }
                    .disabled(nameText.trimmingCharacters(in: .whitespaces) == (savedStore.savedDevice(device.id)?.customName ?? ""))
                }
                Button(role: .destructive) {
                    savedStore.remove(id: device.id)
                    nameText = ""
                } label: {
                    Text("Remove from saved")
                }
            } else {
                Button {
                    if let limit = UnlockLimits.savedDeviceLimit(isPro: store.isPro),
                       savedStore.saved.count >= limit {
                        showPaywall = true
                    } else {
                        savedStore.add(device, customName: "")
                    }
                } label: {
                    Label("Save this device", systemImage: "star")
                }
                if let limit = UnlockLimits.savedDeviceLimit(isPro: store.isPro) {
                    Text(String(localized: "Free plan saves up to \(limit) devices."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Saved device")
        }
    }

    @ViewBuilder
    private var lastSeenPlaceSection: some View {
        if let saved = savedStore.savedDevice(deviceID) {
            Section {
                if !store.isPro {
                    Button {
                        showPaywall = true
                    } label: {
                        Label("Record where it was last seen (Pro)", systemImage: "mappin.and.ellipse")
                    }
                } else if let latitude = saved.lastLatitude, let longitude = saved.lastLongitude {
                    let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
                    Map(position: .constant(.region(MKCoordinateRegion(
                        center: coordinate,
                        span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
                    )))) {
                        Annotation(saved.displayName, coordinate: coordinate) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.title)
                                .foregroundStyle(.red)
                        }
                    }
                    .frame(height: 180)
                    .allowsHitTesting(false)
                    .listRowInsets(EdgeInsets())
                    if let date = saved.lastSeenDate {
                        LabeledContent("Last seen place recorded", value: TimeText.dateTime(date))
                    }
                    if let url = mapsURL(latitude: latitude, longitude: longitude, name: saved.displayName) {
                        Link("Open in Maps", destination: url)
                    }
                } else if location.isAuthorized {
                    Text("Location recording is on. The place will appear here after this device is seen again.")
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        location.requestAndStart()
                    } label: {
                        Label("Turn on last-seen place recording", systemImage: "location.fill")
                    }
                    Text("SignalMate records where your phone was when it last heard this device, so you know where to start looking.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Last-seen place")
            }
        }
    }

    private func mapsURL(latitude: Double, longitude: Double, name: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "maps.apple.com"
        components.queryItems = [
            URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"),
            URLQueryItem(name: "q", value: name)
        ]
        return components.url
    }

    // MARK: - Beep feedback

    private var feedbackBinding: Binding<Bool> {
        Binding(
            get: { feedbackOn },
            set: { newValue in
                if newValue && !UnlockLimits.canUseSoundFeedback(isPro: store.isPro) {
                    showPaywall = true
                    return
                }
                feedbackOn = newValue
                if newValue {
                    startFeedback()
                } else {
                    stopFeedback()
                }
            }
        )
    }

    private func startFeedback() {
        if feedback == nil {
            feedback = FeedbackPlayer()
        }
        beepTask?.cancel()
        beepTask = Task { @MainActor in
            while !Task.isCancelled {
                guard let current = scanner.device(id: deviceID) else {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    continue
                }
                feedback?.beep(sound: true, haptics: true)
                let interval = SignalMath.beepInterval(forSmoothedRSSI: current.smoothedRSSI)
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }

    private func stopFeedback() {
        beepTask?.cancel()
        beepTask = nil
        feedbackOn = false
    }
}
