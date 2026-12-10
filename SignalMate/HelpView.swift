import SwiftUI
import CoreBluetooth
import UIKit

/// Honest expectations, up front. The app this replaces was bought
/// mostly to find Apple Pencils, and most of its 1-star reviews say
/// the Pencil never appeared — because a sleeping or charging Pencil
/// does not broadcast, and no app can hear a silent device. Saying
/// so plainly, before and after download, is a feature.
struct HelpView: View {
    @EnvironmentObject private var scanner: BluetoothScanner
    @EnvironmentObject private var store: StoreManager

    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("SignalMate listens for the Bluetooth signals nearby devices broadcast and shows how strong each one is. Stronger usually means closer. It works best for earbuds, headphones, speakers, trackers, watches, and other devices that are awake and advertising.")
                } header: {
                    Text("What SignalMate can find")
                }

                Section {
                    Text("A device that is asleep, switched off, out of battery, or charging usually broadcasts nothing — and no app can find a silent device. This includes Apple Pencil while it is attached to an iPad or asleep, and many earbuds while they sit in a closed case.")
                    Text("Apple Pencil Pro and AirPods also work with Apple's Find My app, which can show their last known location. Check Find My first, then use SignalMate to close in once the device is awake.")
                    Text("To wake a device up: open its case, press its button, move it, or take it off the charger. Then watch the Nearby list.")
                } header: {
                    Text("What it cannot find")
                }

                Section {
                    Text("Signal strength (dBm) is a rough guide, not a distance. Walls, furniture, your body, and which way the device is facing all change it. Walk slowly, pause in each spot, and follow the trend — getting stronger means you are probably getting closer.")
                    Text("Some devices show no name, or a name you do not recognize. That is normal: iOS hides some names, and nearby devices belonging to other people also appear. Save your own devices and give them names you recognize.")
                } header: {
                    Text("Reading the signal")
                }

                Section {
                    LabeledContent("Bluetooth", value: bluetoothStatusText)
                    if scanner.state == .unauthorized || scanner.state == .poweredOff {
                        Button("Open Settings") { openSettings() }
                    }
                } header: {
                    Text("Status")
                }

                Section {
                    if store.isPro {
                        Label("SignalMate Pro is active. Thank you!", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button {
                            showPaywall = true
                        } label: {
                            Label("SignalMate Pro", systemImage: "star.fill")
                        }
                        Text("Searching is free forever. Pro adds unlimited saved devices, last-seen place recording, and beep + vibration feedback.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Pro")
                }
            }
            .navigationTitle("Help")
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
        }
    }

    private var bluetoothStatusText: String {
        switch scanner.state {
        case .poweredOn: return String(localized: "On")
        case .poweredOff: return String(localized: "Off")
        case .unauthorized: return String(localized: "Permission needed")
        case .unsupported: return String(localized: "Not supported on this device")
        case .resetting: return String(localized: "Restarting…")
        case .unknown: return String(localized: "Starting…")
        @unknown default: return String(localized: "Unknown")
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}
