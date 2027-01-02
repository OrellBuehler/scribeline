#if canImport(RoomPlan) && !targetEnvironment(simulator)
  import Diagnostics
  import RoomPlan
  import RoomPlanning
  import SwiftUI

  struct RoomCamera: UIViewRepresentable {
    let scan: ScanProgress
    let isFinished: Bool

    func makeUIView(context: Context) -> RoomCameraView { RoomCameraView(RoomCapture(scan)) }

    func updateUIView(_ view: RoomCameraView, context: Context) {
      if isFinished { view.stop() }
    }

    static func dismantleUIView(_ view: RoomCameraView, coordinator: Void) { view.stop() }
  }

  final class RoomCameraView: UIView {
    private let capture: RoomCapture
    private var camera: RoomCaptureView?
    private var isStopped = false

    init(_ capture: RoomCapture) {
      self.capture = capture
      super.init(frame: .zero)
      backgroundColor = .black
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      Log.scan.debug("camera view in a window: \(window != nil)")
      setNeedsLayout()
    }

    override func layoutSubviews() {
      super.layoutSubviews()
      if camera == nil, !isStopped, window != nil, !bounds.isEmpty { start() }
      camera?.frame = bounds
    }

    func stop() {
      guard !isStopped else { return }
      isStopped = true
      Log.scan.info("stop the session, was started: \(camera != nil)")
      camera?.captureSession.stop()
    }

    private func start() {
      Log.scan.info("start the session in a view of \(Int(bounds.width)) × \(Int(bounds.height))")
      let camera = RoomCaptureView(frame: bounds)
      camera.isModelEnabled = false
      camera.delegate = capture
      camera.captureSession.delegate = capture
      addSubview(camera)
      self.camera = camera
      camera.captureSession.run(configuration: RoomCaptureSession.Configuration())
    }
  }

  @objc(ScribelineRoomCapture)
  nonisolated final class RoomCapture: NSObject, RoomCaptureViewDelegate, RoomCaptureSessionDelegate {
    private let scan: ScanProgress

    init(_ scan: ScanProgress) {
      self.scan = scan
    }

    required init?(coder: NSCoder) { nil }

    func encode(with coder: NSCoder) {}

    func captureSession(
      _ session: RoomCaptureSession, didStartWith configuration: RoomCaptureSession.Configuration
    ) {
      Log.scan.info("session started")
    }

    func captureSession(_ session: RoomCaptureSession, didProvide instruction: RoomCaptureSession.Instruction) {
      Log.scan.debug("instruction \(instruction)")
    }

    func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
      let found = ScannedRoom(room)
      Task { @MainActor [scan] in
        if scan.found.surfaces.count != found.surfaces.count {
          Log.scan.debug("\(found.surfaces.count) surfaces, \(found.count(of: .wall)) walls")
        }
        scan.found = found
      }
    }

    func captureSession(_ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: (any Error)?) {
      guard let error else { return Log.scan.info("session ended") }
      Log.scan.warning("session ended", error)
      Task { @MainActor [scan] in scan.stop(because: error) }
    }

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: (any Error)?) -> Bool {
      Task { @MainActor [scan] in scan.stop(because: error) }
      return true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {
      if let error { Log.scan.warning("result shown", error) }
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
