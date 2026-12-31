import Diagnostics
import Observation
import RoomPlanning
import SwiftUI

#if canImport(RoomPlan) && !targetEnvironment(simulator)
  import RoomPlan

  enum RoomScan {
    static var isSupported: Bool { RoomCaptureSession.isSupported }
  }
#else
  enum RoomScan {
    static let isSupported = false
  }

  struct RoomCamera: View {
    let scan: ScanProgress
    let isFinished: Bool

    var body: some View { Color.black }
  }
#endif

@MainActor @Observable
final class ScanProgress {
  enum Phase: Equatable {
    case scanning, processing
    case done(ImportedScan, ScanFiles)
    case failed(Message)
  }

  private(set) var phase = Phase.scanning
  private(set) var stoppedEarly: String?
  var found = ScannedRoom(surfaces: [])

  func stop(because error: (any Error)? = nil) {
    guard phase == .scanning || phase == .processing else { return }
    let walls = found.count(of: .wall)
    if let error {
      Log.scan.warning("stopped early, \(walls) walls found", error)
      stoppedEarly = error.localizedDescription
      if walls < 3 { return fail(error) }
    } else {
      Log.scan.info("finish, \(walls) walls found")
    }
    phase = .processing
  }

  func fail(_ error: any Error) {
    Log.scan.error("scan failed", error)
    phase = .failed(Message(title: text("The scan stopped"), details: error.localizedDescription))
  }

  func finish(_ room: ScannedRoom, files: ScanFiles) {
    guard phase == .processing else { return }
    do {
      let imported = try ScanImporter.importScan(room)
      Log.scan.info("plan made, \(imported.shape.walls.count) walls, \(imported.notes.count) notes")
      phase = .done(imported, files)
    } catch {
      Log.scan.error("no plan from \(room.count(of: .wall)) walls", error)
      phase = .failed(Message(
        title: text("The walls do not form a room"),
        details: text("Walk along every wall, corner to corner, until you are back where you started.")
      ))
    }
  }
}
