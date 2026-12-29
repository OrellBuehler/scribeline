import ScribelineStore
import SwiftUI

@main
struct ScribelineApp: App {
  @State private var iCloud: ICloud
  @Environment(\.scenePhase) private var scenePhase
  private let startupError: (any Error)?

  init() {
    let iCloud = ICloud()
    _iCloud = State(initialValue: iCloud)
    do {
      try prepareDependencies {
        if ProcessInfo.processInfo.arguments.contains("-sampleData") {
          try $0.bootstrapSampleDatabase()
        } else {
          iCloud.canSync = try $0.bootstrapDatabase(syncDelegate: iCloud)
        }
      }
      if iCloud.syncs { iCloud.updateSync() }
      startupError = nil
    } catch {
      startupError = error
    }
  }

  var body: some Scene {
    WindowGroup {
      if let startupError {
        ContentUnavailableView(
          "Your projects could not be opened",
          systemImage: "exclamationmark.triangle",
          description: Text(startupError.localizedDescription)
        )
      } else {
        RootView()
          .offersICloud(iCloud)
          .environment(iCloud)
          .task {
            @Dependency(\.defaultDatabase) var database
            try? await database.removeCachedFilesWithoutRecord()
          }
          .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await iCloud.updateAccount()
            await iCloud.backUpIfDue()
          }
          .task(id: scenePhase) {
            if scenePhase == .active { await iCloud.keepSyncRunning() }
          }
      }
    }
  }
}
