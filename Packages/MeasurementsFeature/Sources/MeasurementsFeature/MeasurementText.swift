import Foundation
import ScribelineStore

extension MeasurementSource {
  var isTypedIn: Bool {
    switch self {
    case .tape, .laser, .plan, .other: true
    case .scan, .lidarPhoto: false
    }
  }
}

extension MeasuringEdge {
  var name: String {
    switch self {
    case .front: String(localized: "Front edge", bundle: .module)
    case .back: String(localized: "Back edge", bundle: .module)
    case .tripod: String(localized: "Tripod thread", bundle: .module)
    case .unknown: String(localized: "Not reported", bundle: .module)
    }
  }
}

extension MeasuredLength {
  var title: String {
    label.isEmpty ? String(localized: "Unnamed length", bundle: .module) : label
  }
}

extension Photo {
  var title: String {
    caption.isEmpty ? takenAt.formatted(date: .abbreviated, time: .shortened) : caption
  }
}
