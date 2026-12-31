import ScribelineStore
import ScribelineUI
import SwiftUI

struct SettingsView: View {
  @Environment(ICloud.self) private var iCloud
  @Environment(\.dismiss) private var dismiss
  @State private var list = BackupsInICloud()

  var body: some View {
    @Bindable var iCloud = iCloud
    NavigationStack {
      Form {
        Section {
          Toggle("Sync across devices", isOn: $iCloud.syncs)
            .tint(.green)
            .disabled(!iCloud.isSignedIn && !iCloud.syncs)
        } header: {
          Text("iCloud")
        } footer: {
          if iCloud.isSignedIn, iCloud.isWaitingForSync {
            Text("Sync hasn't started yet. Until then, changes stay on this iPhone.")
          } else if iCloud.isSignedIn {
            Text("Projects, photos, plans and scans stay the same on all your devices. What you delete here is also deleted there.")
          } else {
            Text("Sign in to iCloud in the Settings app to sync. Until then, everything stays on this iPhone.")
          }
        }
        .listRowBackground(Color.surface)

        Section {
          Toggle("Daily backup", isOn: $iCloud.backsUp)
            .tint(.green)
            .disabled(!iCloud.hasDrive && !iCloud.backsUp)
          if iCloud.backsUp {
            LabeledContent("Last backup") {
              if iCloud.isBusy {
                ProgressView()
              } else if let lastBackup = iCloud.lastBackup {
                Text(lastBackup, format: .dateTime.day().month().hour().minute())
              } else {
                Text("None yet")
              }
            }
            Button("Back up now") { Task { await iCloud.backUp() } }
              .disabled(iCloud.isBusy)
          }
          NavigationLink("Restore projects") { BackupsView(list: list) }
        } footer: {
          VStack(alignment: .leading, spacing: Space.s) {
            if let problem = iCloud.problem ?? list.uploadProblem {
              Label(problem, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.ink)
            } else if list.filesToUpload > 0 {
              Text("\(list.filesToUpload) files are not in iCloud yet.")
            }
            if iCloud.hasDrive {
              Text("Keeps the last 7 days and 8 weeks in your iCloud, so you can bring back a deleted project or an earlier version.")
            } else {
              Text("Turn on iCloud Drive in the Settings app to make backups.")
            }
          }
        }
        .listRowBackground(Color.surface)

        Section {
          NavigationLink("Diagnostics") { DiagnosticsView() }
        } footer: {
          Text("Something does not work? Share the log to help find the cause.")
        }
        .listRowBackground(Color.surface)
      }
      .scrollContentBackground(.hidden)
      .background(.canvas)
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done", systemImage: "checkmark") { dismiss() }
        }
      }
    }
    .task { await iCloud.updateAccount() }
    .task { await list.follow(for: iCloud.device) }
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
          if iCloud.hasDrive {
            Label("A daily backup you can go back to", systemImage: "clock.arrow.circlepath")
          }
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
        iCloud.backsUp = iCloud.hasDrive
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
        await iCloud.updateAccount()
        guard !wasOffered, iCloud.isSignedIn else { return }
        if iCloud.syncs || iCloud.backsUp { wasOffered = true } else { isOffering = true }
      }
      .sheet(isPresented: $isOffering) { ICloudOffer().onAppear { wasOffered = true } }
  }
}

extension View {
  func offersICloud(_ iCloud: ICloud) -> some View {
    modifier(ICloudOfferModifier(iCloud: iCloud))
  }
}
