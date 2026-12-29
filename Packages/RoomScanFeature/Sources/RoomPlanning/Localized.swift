import Foundation

#if canImport(Darwin)
  func localized(_ text: String.LocalizationValue) -> String {
    String(localized: text, bundle: .module)
  }
#else
  func localized(_ text: String) -> String { text }
#endif
