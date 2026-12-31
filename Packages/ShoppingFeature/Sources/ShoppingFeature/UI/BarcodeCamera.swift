#if os(iOS)
import Diagnostics
import SwiftUI
import VisionKit

struct BarcodeCamera: UIViewControllerRepresentable {
  let isScanning: Bool
  let onScan: (String) -> Void

  func makeUIViewController(context: Context) -> DataScannerViewController {
    let scanner = DataScannerViewController(
      recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .itf14])],
      qualityLevel: .balanced,
      recognizesMultipleItems: false,
      isHighFrameRateTrackingEnabled: false,
      isPinchToZoomEnabled: true,
      isGuidanceEnabled: false,
      isHighlightingEnabled: true
    )
    scanner.delegate = context.coordinator
    return scanner
  }

  func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
    context.coordinator.onScan = onScan
    if isScanning, !scanner.isScanning {
      do {
        try scanner.startScanning()
        Log.shopping.info("barcode camera started")
      } catch {
        Log.shopping.error("barcode camera can't start", error)
      }
    } else if !isScanning, scanner.isScanning {
      scanner.stopScanning()
    }
  }

  static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
    scanner.stopScanning()
  }

  func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

  final class Coordinator: NSObject, DataScannerViewControllerDelegate {
    var onScan: (String) -> Void

    init(onScan: @escaping (String) -> Void) {
      self.onScan = onScan
    }

    func dataScanner(
      _ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]
    ) {
      for case .barcode(let barcode) in addedItems {
        if let text = barcode.payloadStringValue { onScan(text) }
      }
    }
  }
}
#endif
