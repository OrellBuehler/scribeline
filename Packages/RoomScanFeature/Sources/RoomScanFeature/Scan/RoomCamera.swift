#if canImport(RoomPlan) && !targetEnvironment(simulator)
  import RoomPlan
  import RoomPlanning
  import SwiftUI

  struct RoomCamera: UIViewRepresentable {
    let scan: ScanProgress
    let isFinished: Bool

    func makeCoordinator() -> RoomCapture { RoomCapture(scan) }

    func makeUIView(context: Context) -> RoomCaptureView {
      let view = RoomCaptureView(frame: .zero)
      view.isModelEnabled = false
      view.delegate = context.coordinator
      view.captureSession.delegate = context.coordinator
      view.captureSession.run(configuration: RoomCaptureSession.Configuration())
      return view
    }

    func updateUIView(_ view: RoomCaptureView, context: Context) {
      guard isFinished, !context.coordinator.isStopped else { return }
      context.coordinator.isStopped = true
      view.captureSession.stop()
    }

    static func dismantleUIView(_ view: RoomCaptureView, coordinator: RoomCapture) {
      view.captureSession.stop()
    }
  }

  @objc(ScribelineRoomCapture)
  nonisolated final class RoomCapture: NSObject, RoomCaptureViewDelegate, RoomCaptureSessionDelegate {
    private let scan: ScanProgress
    var isStopped = false

    init(_ scan: ScanProgress) {
      self.scan = scan
    }

    required init?(coder: NSCoder) { nil }

    func encode(with coder: NSCoder) {}

    func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
      let found = ScannedRoom(room)
      Task { @MainActor [scan] in scan.found = found }
    }

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: (any Error)?) -> Bool {
      Task { @MainActor [scan] in scan.stop(because: error) }
      return true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {
      Task { @MainActor [scan] in
        do {
          let files = try await RoomCapture.files(of: processedResult)
          scan.finish(ScannedRoom(processedResult), files: files)
        } catch {
          scan.fail(error)
        }
      }
    }

    @concurrent private static func files(of room: CapturedRoom) async throws -> ScanFiles {
      let url = URL.temporaryDirectory.appending(path: "\(UUID()).usdz")
      defer { try? FileManager.default.removeItem(at: url) }
      try? room.export(to: url, exportOptions: .parametric)
      return ScanFiles(scan: try JSONEncoder().encode(room), model: try? Data(contentsOf: url))
    }
  }

  extension ScannedRoom {
    init(_ room: CapturedRoom) {
      self.init(
        surfaces: room.walls.map { ScannedSurface($0, .wall) }
          + room.floors.map { ScannedSurface($0, .floor) }
          + room.doors.map { ScannedSurface($0, .door) }
          + room.windows.map { ScannedSurface($0, .window) }
          + room.openings.map { ScannedSurface($0, .opening) }
      )
    }
  }

  extension ScannedSurface {
    init(_ surface: CapturedRoom.Surface, _ kind: Kind) {
      let columns = surface.transform.columns
      self.init(
        id: surface.identifier,
        kind: kind,
        parent: surface.parentIdentifier,
        transform: [columns.0, columns.1, columns.2, columns.3],
        dimensions: surface.dimensions,
        polygon: surface.polygonCorners,
        isCurved: surface.curve != nil,
        isUncertain: surface.confidence == .low
      )
    }
  }
#endif
