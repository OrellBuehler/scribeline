import Diagnostics
import ScribelineStore
import ScribelineUI
import SwiftUI

struct BackupsView: View {
  let list: BackupsInICloud
  @Environment(ICloud.self) private var iCloud
  @State private var deleting: Backup?
  @State private var problem: String?

  private var otherDevices: [[Backup]] {
    Dictionary(grouping: list.backups.filter { $0.device != iCloud.device }, by: \.device)
      .values.sorted { $0[0].madeAt > $1[0].madeAt }
  }

  var body: some View {
    List {
      let own = list.backups.filter { $0.device == iCloud.device }
      if !own.isEmpty {
        Section("This iPhone") { rows(own) }
          .listRowBackground(Color.surface)
      }
      ForEach(otherDevices, id: \.[0].device) { backups in
        Section("Another device") {
          rows(backups)
          Button("Delete these backups", role: .destructive) { deleting = backups[0] }
            .disabled(iCloud.isBusy)
        }
        .listRowBackground(Color.surface)
      }
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .overlay {
      if list.backups.isEmpty {
        if list.isLoading {
          ProgressView()
        } else {
          ContentUnavailableView(
            "No backups yet",
            systemImage: "clock.arrow.circlepath",
            description: Text("Turn on the daily backup to be able to go back later.")
          )
        }
      }
    }
    .navigationTitle("Restore projects")
    .navigationBarTitleDisplayMode(.inline)
    .confirmationDialog(
      "Delete all backups of this device?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
      titleVisibility: .visible, presenting: deleting
    ) { backup in
      Button("Delete backups", role: .destructive) {
        Task {
          do {
            try await iCloud.deleteBackups(ofDeviceWith: backup)
          } catch {
            Log.iCloud.error("backups not deleted", error)
            problem = error.localizedDescription
          }
        }
      }
    } message: { newest in
      Text("The newest one is from \(newest.madeAt, format: .dateTime.day().month(.wide).year()). Projects that are only in these backups are lost.")
    }
    .alert("The backups could not be deleted", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) {
      Button("OK") {}
    } message: {
      Text(problem ?? "")
    }
  }

  private func rows(_ backups: [Backup]) -> some View {
    ForEach(backups) { backup in
      NavigationLink { BackupView(backup: backup) } label: {
        Text(backup.madeAt, format: .dateTime.weekday(.wide).day().month(.wide).hour().minute())
      }
    }
  }
}

private struct BackupView: View {
  let backup: Backup
  @Environment(ICloud.self) private var iCloud
  @FetchAll private var current: [Project]
  @State private var projects: [Project]?
  @State private var replacing: Project?
  @State private var isRestoring = false
  @State private var message: String?

  private var deleted: [Project] {
    (projects ?? []).filter { project in !current.contains { $0.id == project.id } }
  }

  var body: some View {
    List(projects ?? []) { project in
      let isDeleted = deleted.contains(project)
      HStack(spacing: Space.m) {
        VStack(alignment: .leading, spacing: Space.xs) {
          Text(project.name)
          Text(isDeleted ? "Not on this iPhone" : "On this iPhone")
            .font(.subheadline)
            .foregroundStyle(.inkSecondary)
        }
        Spacer()
        Button("Restore") {
          if isDeleted { restore([project], savingFirst: false) } else { replacing = project }
        }
        .buttonStyle(.bordered)
        .disabled(isBusy)
      }
      .listRowBackground(Color.surface)
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .overlay {
      if projects == nil || isRestoring { ProgressView() }
    }
    .mainActionBar {
      if deleted.count > 1 {
        Button("Restore \(deleted.count) missing projects") { restore(deleted, savingFirst: false) }
          .disabled(isBusy)
      }
    }
    .navigationTitle(Text(backup.madeAt, format: .dateTime.day().month(.wide)))
    .navigationBarTitleDisplayMode(.inline)
    .onAppear { iCloud.openBackup = backup }
    .onDisappear { iCloud.openBackup = nil }
    .task {
      do {
        projects = try await backup.projects()
      } catch {
        Log.iCloud.error("backup can't be read", error)
        projects = []
        message = describe(error)
      }
    }
    .confirmationDialog(
      "Go back to this version?", isPresented: Binding { replacing != nil } set: { if !$0 { replacing = nil } },
      titleVisibility: .visible, presenting: replacing
    ) { project in
      Button("Replace \(project.name)", role: .destructive) { restore([project], savingFirst: true) }
    } message: { _ in
      Text("Changes made after this backup are removed. The current version is saved as a backup first.")
    }
    .alert("Restore", isPresented: Binding { message != nil } set: { if !$0 { message = nil } }) {
      Button("OK") {}
    } message: {
      Text(message ?? "")
    }
  }

  private var isBusy: Bool { isRestoring || iCloud.isBusy }

  private func restore(_ projects: [Project], savingFirst: Bool) {
    isRestoring = true
    Task {
      defer { isRestoring = false }
      do {
        let missing = try await iCloud.restore(projects.map(\.id), from: backup, savingFirst: savingFirst)
        Log.iCloud.info("restored \(projects.count) projects, \(missing) files missing")
        message =
          missing == 0
          ? String(localized: "Your projects are back.")
          : String(localized: "Your projects are back, but \(missing) files are not in iCloud yet. Try again later to get them.")
      } catch {
        Log.iCloud.error("projects not restored", error)
        message = describe(error)
      }
    }
  }

  private func describe(_ error: any Error) -> String {
    if case BackupError.madeByNewerVersion = error {
      return String(localized: "This backup was made by a newer version of Scribeline. Update the app to open it.")
    }
    return error.localizedDescription
  }
}
