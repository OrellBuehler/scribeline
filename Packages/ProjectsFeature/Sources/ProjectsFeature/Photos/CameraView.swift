import SwiftUI
import UIKit

struct CameraView: UIViewControllerRepresentable {
  static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

  let onCapture: (UIImage) -> Void
  @Environment(\.dismiss) private var dismiss

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let controller = UIImagePickerController()
    controller.sourceType = .camera
    controller.delegate = context.coordinator
    return controller
  }

  func updateUIViewController(_ controller: UIImagePickerController, context: Context) {
    context.coordinator.view = self
  }

  func makeCoordinator() -> Coordinator { Coordinator(view: self) }

  final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    var view: CameraView

    init(view: CameraView) {
      self.view = view
    }

    func imagePickerController(
      _ picker: UIImagePickerController,
      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      if let image = info[.originalImage] as? UIImage { view.onCapture(image) }
      view.dismiss()
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
      view.dismiss()
    }
  }
}
