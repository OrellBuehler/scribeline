import SwiftUI
import VisionKit

struct DocumentCamera: UIViewControllerRepresentable {
  let onFinish: (Result<[UIImage], any Error>) -> Void

  static var isSupported: Bool {
    VNDocumentCameraViewController.isSupported
  }

  func makeCoordinator() -> Coordinator {
    Coordinator(onFinish: onFinish)
  }

  func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
    let controller = VNDocumentCameraViewController()
    controller.delegate = context.coordinator
    return controller
  }

  func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

  final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
    let onFinish: (Result<[UIImage], any Error>) -> Void

    init(onFinish: @escaping (Result<[UIImage], any Error>) -> Void) {
      self.onFinish = onFinish
    }

    func documentCameraViewController(
      _ controller: VNDocumentCameraViewController,
      didFinishWith scan: VNDocumentCameraScan
    ) {
      onFinish(.success((0..<scan.pageCount).map(scan.imageOfPage)))
    }

    func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
      onFinish(.success([]))
    }

    func documentCameraViewController(
      _ controller: VNDocumentCameraViewController,
      didFailWithError error: any Error
    ) {
      onFinish(.failure(error))
    }
  }
}
