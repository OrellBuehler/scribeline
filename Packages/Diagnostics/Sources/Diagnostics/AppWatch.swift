#if os(iOS)
  import AVFoundation
  import UIKit
  import os

  extension Log {
    @MainActor public static func start() {
      watch.start()
    }

    @MainActor private static let watch = AppWatch()
  }

  private final class AppWatch: Sendable {
    private enum State: String {
      case started, active, inactive, background, ended
    }

    private let hangWatch = HangWatch { copySystemLog() }
    private let reports = SystemReports()

    func start() {
      LogFiles.shared.start()
      Log.app.info(facts)
      noteLastRun()
      change(to: .started)
      observeApp()
      observeCamera()
      hangWatch.run()
      reports.start()
    }

    private func noteLastRun() {
      let state = UserDefaults.standard.string(forKey: "diagnosticsState").flatMap(State.init)
      switch state {
      case nil: Log.app.info("last run: none with a log")
      case .background: Log.app.info("last run: ended in the background")
      case .ended: Log.app.info("last run: closed")
      case .started: Log.app.info("last run: ended before it was on the screen")
      case .active, .inactive:
        Log.app.warning("last run: ended while \(state?.rawValue ?? ""), by a crash, by iOS or closed by hand")
      }
    }

    private func change(to state: State) {
      UserDefaults.standard.set(state.rawValue, forKey: "diagnosticsState")
      hangWatch.setActive(state != .background && state != .ended)
      Log.app.info("state: \(state.rawValue)")
    }

    private func observeApp() {
      on(UIApplication.didBecomeActiveNotification) { [self] _ in change(to: .active) }
      on(UIApplication.willResignActiveNotification) { [self] _ in
        change(to: .inactive)
        copySystemLog()
      }
      on(UIApplication.didEnterBackgroundNotification) { [self] _ in change(to: .background) }
      on(UIApplication.willTerminateNotification) { [self] _ in change(to: .ended) }
      on(UIApplication.didReceiveMemoryWarningNotification) { _ in
        Log.app.warning("memory is low, \(size(os_proc_available_memory())) left for the app")
      }
      on(ProcessInfo.thermalStateDidChangeNotification) { _ in
        Log.app.info("heat: \(ProcessInfo.processInfo.thermalState.name)")
      }
      on(.NSProcessInfoPowerStateDidChange) { _ in
        Log.app.info("low power mode: \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off")")
      }
    }

    private func observeCamera() {
      on(AVCaptureSession.didStartRunningNotification) { _ in Log.app.info("camera: started") }
      on(AVCaptureSession.didStopRunningNotification) { _ in Log.app.info("camera: stopped") }
      on(AVCaptureSession.wasInterruptedNotification) { notification in
        let reason = notification.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int
        Log.app.warning("camera: interrupted, reason \(reason.map(String.init) ?? "unknown")")
      }
      on(AVCaptureSession.interruptionEndedNotification) { _ in Log.app.info("camera: interruption ended") }
      on(AVCaptureSession.runtimeErrorNotification) { notification in
        Log.app.error("camera: failed", notification.userInfo?[AVCaptureSessionErrorKey] as? any Error)
      }
    }

    private func on(_ name: Notification.Name, _ action: @escaping @Sendable (Notification) -> Void) {
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil, using: action)
    }
  }

  private func copySystemLog() {
    Task.detached(priority: .utility) { await SystemLog.shared.copyProblems() }
  }

  private var facts: String {
    let info = Bundle.main.infoDictionary ?? [:]
    let version = info["CFBundleShortVersionString"] as? String ?? "?"
    let build = info["CFBundleVersion"] as? String ?? "?"
    #if DEBUG
      let kind = "debug"
    #else
      let kind = "release"
    #endif
    let space = try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
      .volumeAvailableCapacityForImportantUsage
    return [
      "start of Scribeline \(version) (\(build)), \(kind)",
      "\(model), iOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
      "app language \(Bundle.main.preferredLocalizations.first ?? "?"), region \(Locale.current.identifier)",
      "time zone \(TimeZone.current.identifier)",
      "free space \(space.map(size) ?? "?"), memory \(size(ProcessInfo.processInfo.physicalMemory))",
      "heat \(ProcessInfo.processInfo.thermalState.name)",
      "low power mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off")",
    ].joined(separator: "\n")
  }

  private var model: String {
    var system = utsname()
    uname(&system)
    return withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
  }

  private func size(_ bytes: some BinaryInteger) -> String {
    Int64(bytes).formatted(.byteCount(style: .memory).locale(Locale(identifier: "en_US")))
  }

  extension ProcessInfo.ThermalState {
    fileprivate var name: String {
      switch self {
      case .nominal: "none"
      case .fair: "a little"
      case .serious: "serious"
      case .critical: "critical"
      @unknown default: "unknown"
      }
    }
  }
#endif
