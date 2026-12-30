import Foundation

enum LabelLanguage {
  @TaskLocal static var current: String?
}

#if canImport(Darwin)
  func localized(_ text: String.LocalizationValue) -> String {
    let language = LabelLanguage.current.flatMap { Bundle.module.path(forResource: $0, ofType: "lproj") }
    return String(localized: text, bundle: language.flatMap(Bundle.init(path:)) ?? .module)
  }
#else
  func localized(_ text: String) -> String { text }
#endif
