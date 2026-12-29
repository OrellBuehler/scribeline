import ScribelineStore
import ScribelineUI
import SwiftUI

struct BackupsView: View {
  @Environment(ICloud.self) private var iCloud
  @State private var list = BackupsInICloud()

  var body: some View {
    List {
      section("This iPhone", backups: list.backups.filter { $0.device == iCloud.device })
      section("Other devices", backups: list.backups.filter { $0.device != iCloud.device })
    }
    .overlay {
      if list.backups.isEmpty {
        if list.isLoading, iCloud.isSignedIn {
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
    .task { await list.follow() }
  }

  @ViewBuilder private func section(_ title: LocalizedStringKey, backups: [Backup]) -> some View {
    if !backups.isEmpty {
      Section(title) {
        ForEach(backups) { backup in
          NavigationLink { BackupView(backup: backup) } label: {
            VStack(alignment: .leading, spacing: Space.xs) {
              Text(backup.madeAt, format: .dateTime.weekday(.wide).day().month(.wide).hour().minute())
              if list.waitingToUpload.contains(backup.id) {
                Text("Not in iCloud yet")
                  .font(.subheadline)
                  .foregroundStyle(.inkSecondary)
              }
            }
          }
        }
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
    }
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
    .task {
      do {
        projects = try await backup.projects()
      } catch {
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

  private var isBusy: Bool { isRestoring || iCloud.isBackingUp }

  private func restore(_ projects: [Project], savingFirst: Bool) {
    isRestoring = true
    Task {
      defer { isRestoring = false }
      do {
        let missing = try await iCloud.restore(projects.map(\.id), from: backup, savingFirst: savingFirst)
        message =
          missing == 0
          ? String(localized: "Your projects are back.")
          : String(localized: "Your projects are back, but \(missing) files are not in iCloud yet. Try again later to get them.")
      } catch {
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
