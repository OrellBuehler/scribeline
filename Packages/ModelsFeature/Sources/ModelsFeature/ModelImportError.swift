import Foundation

enum ModelImportError: LocalizedError, Equatable {
  case noModel
  case severalModels
  case unreadable
  case conversionFailed
  case wrongSize
  case notDownloaded

  var errorDescription: String? {
    switch self {
    case .noModel: String(localized: "Choose a USDZ, OBJ or STL file.", bundle: .module)
    case .severalModels: String(localized: "Add one model at a time.", bundle: .module)
    case .unreadable: String(localized: "This file has no 3D shape Scribeline can read.", bundle: .module)
    case .conversionFailed: String(localized: "This model couldn’t be converted.", bundle: .module)
    case .notDownloaded: String(localized: "The original file is still on its way from iCloud.", bundle: .module)
    case .wrongSize: String(localized: "This model changed size during conversion, so it wasn’t added.", bundle: .module)
    }
  }
}
