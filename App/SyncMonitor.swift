import CloudKit
import ScribelineStore
import SwiftUI

@MainActor @Observable
final class SyncMonitor: SyncEngineDelegate {
  var didAccountChange = false
  var isStorageFull = false

  @MainActor func syncEngine(
    _ syncEngine: SyncEngine,
    accountChanged changeType: CKSyncEngine.Event.AccountChange.ChangeType
  ) async {
    switch changeType {
    case .signOut, .switchAccounts: didAccountChange = true
    case .signIn: break
    @unknown default: break
    }
  }

  nonisolated func syncEngine(_ syncEngine: SyncEngine, quotaExceeded: Bool, scope: CKDatabase.Scope) {
    guard quotaExceeded else { return }
    Task { @MainActor in isStorageFull = true }
  }

  func removeLocalData() async {
    @Dependency(\.defaultSyncEngine) var syncEngine
    try? await syncEngine.deleteLocalData()
  }
}

extension View {
  func syncAlerts(_ sync: SyncMonitor) -> some View {
    @Bindable var sync = sync
    return
      self
      .alert("Your iCloud account changed", isPresented: $sync.didAccountChange) {
        Button("Keep projects", role: .cancel) {}
        Button("Remove from this iPhone", role: .destructive) {
          Task { await sync.removeLocalData() }
        }
      } message: {
        Text("Do you want to keep the projects on this iPhone? Projects in iCloud are not affected.")
      }
      .alert("iCloud storage is full", isPresented: $sync.isStorageFull) {
        Button("OK", role: .cancel) {}
      } message: {
        Text("Changes stay on this iPhone and sync again once there is space.")
      }
  }
}
