import CloudKit
import ScribelineStore
import SwiftUI

@Observable
final class ICloud: SyncEngineDelegate {
  var canSync = false
  var didAccountChange = false
  var isStorageFull = false
  private(set) var isBackingUp = false
  private(set) var problem: String?

  var syncs = UserDefaults.standard.bool(forKey: "syncsWithICloud") {
    didSet {
      UserDefaults.standard.set(syncs, forKey: "syncsWithICloud")
      updateSync()
    }
  }

  var backsUp = UserDefaults.standard.bool(forKey: "backsUpToICloud") {
    didSet {
      UserDefaults.standard.set(backsUp, forKey: "backsUpToICloud")
      if backsUp { Task { await backUpIfDue() } }
    }
  }

  private(set) var lastBackup = UserDefaults.standard.object(forKey: "lastBackup") as? Date {
    didSet { UserDefaults.standard.set(lastBackup, forKey: "lastBackup") }
  }

  @ObservationIgnored @Dependency(\.defaultDatabase) private var database
  @ObservationIgnored @Dependency(\.defaultSyncEngine) private var syncEngine

  let device = UIDevice.current.identifierForVendor?.uuidString ?? "iPhone"

  var isSignedIn: Bool { FileManager.default.ubiquityIdentityToken != nil }

  func backUpIfDue() async {
    guard backsUp, lastBackup.map({ Date().timeIntervalSince($0) > 20 * 3600 }) ?? true else { return }
    await backUp()
  }

  func backUp() async {
    problem = nil
    do {
      try await saveBackup()
    } catch {
      problem = error.localizedDescription
    }
  }

  func restore(_ projectIDs: [Project.ID], from backup: Backup, savingFirst: Bool) async throws -> Int {
    if savingFirst { try await saveBackup() }
    return try await database.restore(projectIDs, from: backup)
  }

  func removeLocalData() async {
    await withErrorReporting { try await syncEngine.deleteLocalData() }
  }

  func syncEngine(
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

  private func updateSync() {
    guard canSync else { return }
    guard syncs else { return syncEngine.stop() }
    Task {
      guard syncs else { return }
      await withErrorReporting { try await syncEngine.start() }
    }
  }

  private func saveBackup() async throws {
    guard !isBackingUp else { return }
    isBackingUp = true
    let activity = UIApplication.shared.beginBackgroundTask()
    defer {
      isBackingUp = false
      UIApplication.shared.endBackgroundTask(activity)
    }
    guard let folder = await Backup.folderInICloud(for: device) else { throw ICloudError.driveIsOff }
    try await database.makeBackup(in: folder)
    lastBackup = Date()
    await withErrorReporting {
      try await Backup.removeOld(in: folder)
      try await Backup.freeLocalCopies(in: folder)
    }
  }
}

enum ICloudError: LocalizedError {
  case driveIsOff

  var errorDescription: String? {
    String(localized: "Sign in to iCloud and turn on iCloud Drive in the Settings app.")
  }
}

extension View {
  func iCloudAlerts(_ iCloud: ICloud) -> some View {
    @Bindable var iCloud = iCloud
    return
      self
      .alert("Your iCloud account changed", isPresented: $iCloud.didAccountChange) {
        Button("Keep projects", role: .cancel) {}
        Button("Remove from this iPhone", role: .destructive) {
          Task { await iCloud.removeLocalData() }
        }
      } message: {
        Text("Do you want to keep the projects on this iPhone? Projects in iCloud are not affected.")
      }
      .alert("iCloud storage is full", isPresented: $iCloud.isStorageFull) {
        Button("OK", role: .cancel) {}
      } message: {
        Text("Changes stay on this iPhone and sync again once there is space.")
      }
  }
}
