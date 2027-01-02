@preconcurrency import AVFoundation
import SwiftUI

struct CameraPreview: UIViewRepresentable {
  let camera: DepthCamera

  func makeUIView(context: Context) -> PreviewView {
    let view = PreviewView()
    view.show(camera)
    return view
  }

  func updateUIView(_ view: PreviewView, context: Context) {}
}

final class PreviewView: UIView {
  private var rotation: AVCaptureDevice.RotationCoordinator?
  private var observations: [NSKeyValueObservation] = []

  override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

  private var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

  func show(_ camera: DepthCamera) {
    preview.session = camera.session
    preview.videoGravity = .resizeAspect
    guard let device = DepthCamera.device else { return }
    let rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: preview)
    self.rotation = rotation
    observations = [
      rotation.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] _, change in
        guard let angle = change.newValue else { return }
        Task { @MainActor in self?.turn(to: angle) }
      },
      rotation.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.initial, .new]) { _, change in
        guard let angle = change.newValue else { return }
        Task { await camera.turn(to: angle) }
      },
    ]
  }

  private func turn(to angle: CGFloat) {
    guard let connection = preview.connection, connection.isVideoRotationAngleSupported(angle) else { return }
    connection.videoRotationAngle = angle
  }
}
