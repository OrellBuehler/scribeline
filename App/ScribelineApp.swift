import ScribelineStore
import SwiftUI

@main
struct ScribelineApp: App {
  @State private var sync: SyncMonitor
  private let startupError: (any Error)?

  init() {
    let sync = SyncMonitor()
    _sync = State(initialValue: sync)
    do {
      try prepareDependencies {
        if ProcessInfo.processInfo.arguments.contains("-sampleData") {
          try $0.bootstrapSampleDatabase()
        } else {
          try $0.bootstrapDatabase(syncDelegate: sync)
        }
      }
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
          .syncAlerts(sync)
          .task {
            @Dependency(\.defaultDatabase) var database
            try? await database.removeCachedFilesWithoutRecord()
          }
      }
    }
  }
}
