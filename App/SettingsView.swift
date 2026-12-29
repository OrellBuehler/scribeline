import ScribelineStore
import ScribelineUI
import SwiftUI

struct SettingsView: View {
  @Environment(ICloud.self) private var iCloud
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    @Bindable var iCloud = iCloud
    NavigationStack {
      Form {
        Section {
          Toggle("Sync across devices", isOn: $iCloud.syncs)
            .disabled(!iCloud.canSync)
        } header: {
          Text("iCloud")
        } footer: {
          Text("Projects, photos, plans and scans stay the same on all your devices. What you delete here is also deleted there.")
        }

        Section {
          Toggle("Daily backup", isOn: $iCloud.backsUp)
          if iCloud.backsUp {
            LabeledContent("Last backup") {
              if iCloud.isBackingUp {
                ProgressView()
              } else if let lastBackup = iCloud.lastBackup {
                Text(lastBackup, format: .dateTime.day().month().hour().minute())
              } else {
                Text("None yet")
              }
            }
            Button("Back up now") { Task { await iCloud.backUp() } }
              .disabled(iCloud.isBackingUp)
          }
          NavigationLink("Restore projects") { BackupsView() }
        } footer: {
          VStack(alignment: .leading, spacing: Space.s) {
            if let problem = iCloud.problem {
              Label(problem, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.ink)
            }
            Text("Keeps the last 7 days and 8 weeks in your iCloud, so you can bring back a deleted project or an earlier version.")
          }
        }

        if !iCloud.isSignedIn {
          Section {
            Text("To use iCloud, sign in and turn on iCloud Drive in the Settings app. Without it, everything stays on this iPhone.")
              .foregroundStyle(.inkSecondary)
          }
        }
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done", systemImage: "checkmark") { dismiss() }
        }
      }
    }
  }
}

struct ICloudOffer: View {
  @Environment(ICloud.self) private var iCloud
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.xl) {
        Image(systemName: "icloud")
          .font(.largeTitle)
          .foregroundStyle(.inkSecondary)
          .accessibilityHidden(true)
        Text("Keep your projects in iCloud?")
          .font(.title.bold())
        VStack(alignment: .leading, spacing: Space.l) {
          Label("The same projects on all your devices", systemImage: "arrow.triangle.2.circlepath")
          Label("A daily backup you can go back to", systemImage: "clock.arrow.circlepath")
        }
        Text("You can change this at any time in the settings. Without iCloud, everything stays on this iPhone.")
          .font(.subheadline)
          .foregroundStyle(.inkSecondary)
      }
      .foregroundStyle(.ink)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Space.xl)
    }
    .background(.canvas)
    .mainActionBar {
      Button("Use iCloud") {
        iCloud.syncs = true
        iCloud.backsUp = true
        dismiss()
      }
      Button("Not now") { dismiss() }
        .buttonStyle(.sideAction)
    }
    .presentationDetents([.medium, .large])
  }
}

private struct ICloudOfferModifier: ViewModifier {
  let iCloud: ICloud
  @AppStorage("wasOfferedICloud") private var wasOffered = false
  @State private var isOffering = false

  func body(content: Content) -> some View {
    content
      .task {
        guard !wasOffered, iCloud.canSync, iCloud.isSignedIn else { return }
        wasOffered = true
        isOffering = !iCloud.syncs && !iCloud.backsUp
      }
      .sheet(isPresented: $isOffering) { ICloudOffer() }
  }
}

extension View {
  func offersICloud(_ iCloud: ICloud) -> some View {
    modifier(ICloudOfferModifier(iCloud: iCloud))
  }
}
