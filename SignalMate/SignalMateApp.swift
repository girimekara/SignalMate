import SwiftUI

@main
struct SignalMateApp: App {
    @StateObject private var store = StoreManager()
    @StateObject private var scanner = BluetoothScanner()
    @StateObject private var savedStore = SavedStore()
    @StateObject private var location = LocationProvider()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(scanner)
                .environmentObject(savedStore)
                .environmentObject(location)
        }
    }
}
