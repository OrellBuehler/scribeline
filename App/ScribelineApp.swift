import Diagnostics
import ScribelineStore
import SwiftUI

@main
struct ScribelineApp: App {
  @State private var iCloud: ICloud
  @Environment(\.scenePhase) private var scenePhase
  private let startupError: (any Error)?

  init() {
    Log.start()
    IssueLog.start()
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
      Log.storage.error("the database can't be opened", error)
      startupError = error
    }
  }

  var body: some Scene {
    WindowGroup {
      if let startupError {
        NavigationStack {
          ContentUnavailableView {
            Label("Your projects could not be opened", systemImage: "exclamationmark.triangle")
          } description: {
            Text(startupError.localizedDescription)
          } actions: {
            NavigationLink("Diagnostics") { DiagnosticsView() }
          }
        }
      } else {
        RootView()
          .offersICloud(iCloud)
          .environment(iCloud)
          .task {
            @Dependency(\.defaultDatabase) var database
            await withErrorReporting {
              let counts = try await database.recordCounts()
              Log.storage.info("database: \(counts)")
            }
            await withErrorReporting { try await database.removeCachedFilesWithoutRecord() }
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
