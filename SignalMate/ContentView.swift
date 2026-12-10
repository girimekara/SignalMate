import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: StoreManager
    @EnvironmentObject private var scanner: BluetoothScanner
    @EnvironmentObject private var savedStore: SavedStore
    @EnvironmentObject private var location: LocationProvider
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            DeviceListView()
                .tabItem {
                    Label("Nearby", systemImage: "antenna.radiowaves.left.and.right")
                }
            SavedDevicesView()
                .tabItem {
                    Label("Saved", systemImage: "star.fill")
                }
            HelpView()
                .tabItem {
                    Label("Help", systemImage: "questionmark.circle")
                }
        }
        .onAppear {
            scanner.setSavedIDs(savedStore.saved.map(\.id))
            scanner.startScanning()
            if store.isPro {
                location.startIfAuthorized()
            }
        }
        .onChange(of: savedStore.saved) { _, saved in
            scanner.setSavedIDs(saved.map(\.id))
        }
        .onChange(of: scanner.devices) { _, devices in
            // Record last-seen for saved devices. Location is only
            // attached for Pro users who granted permission.
            let coordinate = (store.isPro && location.isAuthorized)
                ? location.lastLocation?.coordinate
                : nil
            savedStore.recordSightings(
                Array(devices.values),
                latitude: coordinate?.latitude,
                longitude: coordinate?.longitude
            )
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                scanner.startScanning()
            } else if phase == .background {
                scanner.stopScanning()
            }
        }
    }
}
