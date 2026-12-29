import MeasurementInput
import ScribelineUI
import SwiftUI

struct LaserView: View {
    let laser: LaserConnection
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    status
                    if laser.state == .searching {
                        ForEach(laser.found) { found in
                            Button {
                                laser.connect(found)
                            } label: {
                                Label { Text(verbatim: found.name) } icon: { Image(systemName: "ruler") }
                            }
                            .buttonStyle(.sideAction)
                        }
                    }
                    Callout(
                        .note,
                        title: String(localized: "Experimental", bundle: .module),
                        message: String(
                            localized: "The laser connection has not been tested on a real device yet. Compare every value with the laser’s display before you save it.",
                            bundle: .module
                        )
                    )
                }
                .padding(Space.l)
            }
            .background(.canvas)
            .navigationTitle(Text("Laser measure", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Close", bundle: .module) }
                }
            }
            .mainActionBar { action }
        }
        .presentationDetents([.medium, .large])
        .sensoryFeedback(.success, trigger: laser.state == .ready)
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.m) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.ink)
                if laser.state == .searching || laser.state == .connecting {
                    ProgressView()
                }
            }
            Text(explanation)
                .font(.subheadline)
                .foregroundStyle(.inkSecondary)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch laser.state {
        case .off: String(localized: "Connect a laser", bundle: .module)
        case .bluetoothOff: String(localized: "Bluetooth is off", bundle: .module)
        case .notAllowed: String(localized: "Bluetooth is not allowed", bundle: .module)
        case .notSupported: String(localized: "No Bluetooth on this device", bundle: .module)
        case .searching: String(localized: "Searching", bundle: .module)
        case .connecting: String(localized: "Connecting", bundle: .module)
        case .ready: laser.current?.name ?? ""
        case .asleep: String(localized: "Laser out of reach", bundle: .module)
        case .incompatible: String(localized: "This laser does not work yet", bundle: .module)
        }
    }

    private var explanation: String {
        switch laser.state {
        case .off:
            String(localized: "Works with Bosch GLM 50-27 C and GLM 50-27 CG.", bundle: .module)
        case .bluetoothOff:
            String(localized: "Turn on Bluetooth on this device. The search then starts by itself.", bundle: .module)
        case .notAllowed:
            String(localized: "Allow Bluetooth for Scribeline in Settings to receive values from your laser.", bundle: .module)
        case .notSupported:
            String(localized: "You can still type in every length by hand.", bundle: .module)
        case .searching:
            String(localized: "Switch on the laser and its Bluetooth, then keep it close.", bundle: .module)
        case .connecting:
            String(localized: "Keep the laser switched on.", bundle: .module)
        case .ready:
            String(localized: "Connected. Press the button on the laser, and the value lands in the length field.", bundle: .module)
        case .asleep:
            String(localized: "Switch the laser on again. It reconnects by itself.", bundle: .module)
        case .incompatible:
            String(localized: "It connected, but does not offer its values the way Scribeline expects.", bundle: .module)
        }
    }

    @ViewBuilder private var action: some View {
        switch laser.state {
        case .off, .incompatible:
            Button { laser.search() } label: { Text("Search for a laser", bundle: .module) }
        case .notAllowed:
            Button {
                if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
            } label: {
                Text("Open Settings", bundle: .module)
            }
        case .searching, .connecting:
            Button { laser.stopSearching() } label: { Text("Stop", bundle: .module) }
        case .ready:
            Button { dismiss() } label: { Text("Measure", bundle: .module) }
            Button { laser.disconnect() } label: { Text("Disconnect", bundle: .module) }
                .buttonStyle(.sideAction)
        case .asleep:
            Button { laser.disconnect() } label: { Text("Disconnect", bundle: .module) }
        case .bluetoothOff, .notSupported:
            EmptyView()
        }
    }
}
