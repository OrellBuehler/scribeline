@preconcurrency import AVFoundation
import RoomPlanning
import ScribelineStore

enum DepthCameraError: Error {
  case noCamera, noDepth, noPhoto
}

actor DepthCamera {
  static let isSupported = device != nil

  static var device: AVCaptureDevice? {
    AVCaptureDevice.default(.builtInLiDARDepthCamera, for: .video, position: .back)
  }

  nonisolated(unsafe) let session = AVCaptureSession()
  private let output = AVCapturePhotoOutput()
  private let queue = DispatchSerialQueue(label: "DepthCamera")
  private var capture: PhotoCapture?
  private var isReady = false

  nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

  func start() throws {
    if !isReady { try configure() }
    session.startRunning()
    if !session.isRunning { throw DepthCameraError.noCamera }
  }

  func stop() {
    session.stopRunning()
  }

  func turn(to angle: CGFloat) {
    guard let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(angle) else {
      return
    }
    connection.videoRotationAngle = angle
  }

  func takePhoto() async throws -> PhotoShot {
    guard capture == nil, output.connection(with: .video)?.isActive == true else { throw DepthCameraError.noPhoto }
    let settings = AVCapturePhotoSettings()
    settings.isDepthDataDeliveryEnabled = true
    settings.isDepthDataFiltered = false
    settings.embedsDepthDataInPhoto = false
    defer { capture = nil }
    return try await withCheckedThrowingContinuation { continuation in
      let capture = PhotoCapture(continuation)
      self.capture = capture
      output.capturePhoto(with: settings, delegate: capture)
    }
  }

  private func configure() throws {
    guard let device = Self.device else { throw DepthCameraError.noCamera }
    let input = try AVCaptureDeviceInput(device: device)
    session.beginConfiguration()
    defer { session.commitConfiguration() }
    session.sessionPreset = .photo
    guard session.canAddInput(input), session.canAddOutput(output) else { throw DepthCameraError.noCamera }
    session.addInput(input)
    session.addOutput(output)
    guard output.isDepthDataDeliverySupported else { throw DepthCameraError.noDepth }
    output.isDepthDataDeliveryEnabled = true
    isReady = true
  }
}

private final class PhotoCapture: NSObject, AVCapturePhotoCaptureDelegate {
  private let continuation: CheckedContinuation<PhotoShot, any Error>
  private var result: Result<PhotoShot, any Error> = .failure(DepthCameraError.noPhoto)

  init(_ continuation: CheckedContinuation<PhotoShot, any Error>) {
    self.continuation = continuation
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?
  ) {
    result = Result {
      if let error { throw error }
      return try PhotoShot(photo)
    }
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput, didFinishCaptureFor settings: AVCaptureResolvedPhotoSettings, error: (any Error)?
  ) {
    continuation.resume(with: result)
  }
}

extension PhotoShot {
  init(_ photo: AVCapturePhoto) throws {
    guard let data = photo.fileDataRepresentation(), let image = PhotoImage.jpeg(from: data) else {
      throw DepthCameraError.noPhoto
    }
    let orientation = photo.metadata[kCGImagePropertyOrientation as String] as? UInt32
    let upright = photo.depthData?.applyingExifOrientation(orientation.flatMap(CGImagePropertyOrientation.init) ?? .up)
    guard let upright, upright.depthDataAccuracy == .absolute, let depth = DepthMap(upright) else {
      throw DepthCameraError.noDepth
    }
    self.init(image: image, depth: depth)
  }
}

extension DepthMap {
  init?(_ depthData: AVDepthData) {
    let depth = depthData.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)
    guard let camera = depth.cameraCalibrationData else { return nil }
    let buffer = depth.depthDataMap
    let (width, height) = (CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer))
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
    let meters = (0..<height).flatMap { row in
      UnsafeBufferPointer(start: (base + row * bytesPerRow).assumingMemoryBound(to: Float.self), count: width)
    }
    let size = camera.intrinsicMatrixReferenceDimensions
    let columns = camera.intrinsicMatrix.columns
    let bend = camera.lensDistortionCenter
    self.init(
      width: width,
      height: height,
      meters: meters,
      lens: Lens(
        focal: Vec2(Double(columns.0.x), Double(columns.1.y)),
        center: Vec2(Double(columns.2.x), Double(columns.2.y)),
        distortionCenter: Vec2(bend.x, bend.y),
        straightening: camera.inverseLensDistortionLookupTable.map(floats) ?? []
      )
      .scaled(from: Vec2(size.width, size.height), to: Vec2(Double(width), Double(height)))
    )
  }
}

private func floats(_ data: Data) -> [Float] {
  var result = [Float](repeating: 0, count: data.count / MemoryLayout<Float>.size)
  _ = result.withUnsafeMutableBytes { data.copyBytes(to: $0) }
  return result
}
