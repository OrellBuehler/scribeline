import CloudKit
import Diagnostics
import ScribelineStore
import SwiftUI

@MainActor @Observable
final class ICloud: SyncEngineDelegate {
  enum AccountChange {
    case signedOut, switched
  }

  var canSync = false
  var accountChange: AccountChange?
  var isStorageFull = false
  private(set) var isSignedIn = false
  private(set) var hasDrive = false
  private(set) var problem: String?
  @ObservationIgnored var openBackup: Backup?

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

  @ObservationIgnored private var account = UserDefaults.standard.string(forKey: "iCloudAccount") {
    didSet { UserDefaults.standard.set(account, forKey: "iCloudAccount") }
  }

  let device = UIDevice.current.identifierForVendor?.uuidString ?? "iPhone"
  var isBusy: Bool { work != nil }

  private var work: Task<Void, Never>?
  @ObservationIgnored private var syncChange: Task<Void, Never>?
  @ObservationIgnored private var lastSyncState: String?
  @ObservationIgnored @Dependency(\.defaultDatabase) private var database
  @ObservationIgnored @Dependency(\.defaultSyncEngine) private var syncEngine

  func updateAccount() async {
    hasDrive = FileManager.default.ubiquityIdentityToken != nil
    guard canSync else { return }
    isSignedIn = await accountStatus() == .available
    Log.iCloud.info("signed in: \(isSignedIn), Drive: \(hasDrive), sync: \(syncs), backup: \(backsUp)")
  }

  func updateSync() {
    changeSync { [self] in
      guard syncs else { return syncEngine.stop() }
      guard let current = await currentAccount() else { return }
      if let account, account != current {
        syncEngine.stop()
        accountChange = .switched
      } else {
        account = current
        try await syncEngine.start()
      }
    }
  }

  func keepSyncRunning() async {
    while !Task.isCancelled {
      if canSync, syncs, accountChange == nil, !syncEngine.isRunning { updateSync() }
      await logSync()
      try? await Task.sleep(for: .seconds(60))
    }
  }

  func keepProjects(after change: AccountChange) {
    guard change == .switched else { return }
    changeSync { [self] in
      try await database.sendEverythingToNewAccount()
      account = await currentAccount()
      if syncs { try await syncEngine.start() }
    }
  }

  func removeProjects() {
    changeSync { [self] in
      try await syncEngine.deleteLocalData()
      account = await currentAccount()
      if !syncs { syncEngine.stop() }
    }
  }

  func backUpIfDue() async {
    guard backsUp, !isBusy, lastBackup.map({ Date().timeIntervalSince($0) > 20 * 3600 }) ?? true else { return }
    await backUp()
  }

  func backUp() async {
    problem = nil
    do {
      try await oneAtATime { [self] in
        let folder = try await saveBackup()
        Log.iCloud.info("backup made")
        await withErrorReporting {
          try await Backup.removeOld(in: folder, keeping: openBackup)
          try await Backup.freeLocalCopies(in: folder)
        }
      }
    } catch {
      Log.iCloud.error("backup not made", error)
      problem = error.localizedDescription
    }
  }

  func restore(_ projectIDs: [Project.ID], from backup: Backup, savingFirst: Bool) async throws -> Int {
    try await oneAtATime { [self] in
      if savingFirst { _ = try await saveBackup() }
      return try await database.restore(projectIDs, from: backup)
    }
  }

  func deleteBackups(ofDeviceWith backup: Backup) async throws {
    try await oneAtATime { try await backup.removeAllOfItsDevice() }
  }

  @MainActor func syncEngine(
    _ syncEngine: SyncEngine,
    accountChanged changeType: CKSyncEngine.Event.AccountChange.ChangeType
  ) async {
    Log.iCloud.info("account changed")
    switch changeType {
    case .signIn(let user), .switchAccounts(_, let user):
      if let account, account != user.recordName { syncEngine.stop() }
      updateSync()
    case .signOut:
      accountChange = .signedOut
    @unknown default:
      break
    }
  }

  nonisolated func syncEngine(_ syncEngine: SyncEngine, quotaExceeded: Bool, scope: CKDatabase.Scope) {
    guard quotaExceeded else { return }
    Log.iCloud.warning("iCloud storage is full")
    Task { @MainActor in isStorageFull = true }
  }

  private func currentAccount() async -> String? {
    guard await accountStatus() == .available else { return nil }
    do {
      return try await CKContainer.default().userRecordID().recordName
    } catch {
      Log.iCloud.error("account can't be read", error)
      return nil
    }
  }

  private func accountStatus() async -> CKAccountStatus? {
    do {
      return try await CKContainer.default().accountStatus()
    } catch {
      Log.iCloud.error("account status can't be read", error)
      return nil
    }
  }

  private func logSync() async {
    guard canSync, syncs else { return }
    do {
      let waiting = try await database.recordsNotInICloud()
      let state = "sync running: \(syncEngine.isRunning), not in iCloud yet: \(waiting.isEmpty ? "nothing" : waiting)"
      if state != lastSyncState { Log.iCloud.info(state) }
      lastSyncState = state
    } catch {
      Log.iCloud.error("sync state can't be read", error)
    }
  }

  private func changeSync(_ change: @escaping @MainActor () async throws -> Void) {
    guard canSync else { return }
    let previous = syncChange
    syncChange = Task {
      await previous?.value
      await withErrorReporting { try await change() }
    }
  }

  private func oneAtATime<Result: Sendable>(_ body: @escaping @MainActor () async throws -> Result) async throws -> Result {
    while let work { await work.value }
    let task = Task {
      defer { work = nil }
      return try await body()
    }
    work = Task { _ = await task.result }
    let activity = UIApplication.shared.beginBackgroundTask()
    defer { UIApplication.shared.endBackgroundTask(activity) }
    return try await task.value
  }

  private func saveBackup() async throws -> URL {
    guard let folder = await Backup.folderInICloud(for: device) else { throw ICloudError.driveIsOff }
    try await database.makeBackup(in: folder)
    lastBackup = Date()
    return folder
  }
}

enum ICloudError: LocalizedError {
  case driveIsOff

  var errorDescription: String? {
    String(localized: "Sign in to iCloud and turn on iCloud Drive in the Settings app.")
  }
}

private struct ICloudAlerts: ViewModifier {
  let isActive: Bool
  @Environment(ICloud.self) private var iCloud

  func body(content: Content) -> some View {
    content
      .alert(
        "Your iCloud account changed",
        isPresented: Binding { isActive && iCloud.accountChange != nil } set: { if !$0 { iCloud.accountChange = nil } },
        presenting: iCloud.accountChange
      ) { change in
        Button("Keep projects", role: .cancel) { iCloud.keepProjects(after: change) }
        Button("Remove from this iPhone", role: .destructive) { iCloud.removeProjects() }
      } message: { change in
        switch change {
        case .signedOut:
          Text("Do you want to keep the projects on this iPhone? If you remove them, changes that were not in iCloud yet are lost.")
        case .switched:
          Text(
            "If you keep the projects on this iPhone, they are also added to the new account. If you remove them, changes that were not in iCloud yet are lost."
          )
        }
      }
      .alert(
        "iCloud storage is full",
        isPresented: Binding { isActive && iCloud.isStorageFull } set: { if !$0 { iCloud.isStorageFull = false } }
      ) {
        Button("OK", role: .cancel) {}
      } message: {
        Text("Changes stay on this iPhone and sync again once there is space.")
      }
  }
}

extension View {
  func iCloudAlerts(isActive: Bool = true) -> some View {
    modifier(ICloudAlerts(isActive: isActive))
  }
}
