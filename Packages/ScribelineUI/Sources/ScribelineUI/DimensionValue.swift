import ScribelineCore
import SwiftUI

public struct DimensionValue: Equatable, Sendable {
  public var number: String
  public var unit: String
  public var source: String?
  public var isConfirmed: Bool

  public init(_ number: String, unit: String, source: String? = nil, isConfirmed: Bool = true) {
    self.number = number
    self.unit = unit
    self.source = source
    self.isConfirmed = isConfirmed
  }

  public init(_ measured: MeasuredLength, unit: LengthUnit? = nil, locale: Locale = .autoupdatingCurrent) {
    let isConfirmed = measured.status == .confirmed
    let unit = unit ?? (isConfirmed ? .millimeters : .meters)
    let length =
      isConfirmed
      ? measured.length
      : Length(tenthsOfMillimeter: Int((Double(measured.length.rawValue) / 100).rounded()) * 100)
    let digits: ClosedRange<Int> =
      switch unit {
      case .millimeters: isConfirmed ? 0...1 : 0...0
      case .centimeters: isConfirmed ? 0...2 : 0...0
      case .meters: isConfirmed ? 2...4 : 2...2
      }
    self.init(
      length.value(in: unit).formatted(
        .number.precision(.fractionLength(digits)).grouping(.never).locale(locale)
      ),
      unit: unit.symbol,
      source: measured.source == .other ? nil : measured.source.name,
      isConfirmed: isConfirmed
    )
  }

  var needsSourceLabel: Bool { source != nil || !isConfirmed }

  var accessibilityText: Text {
    switch (isConfirmed, source) {
    case (true, let source?): Text("\(number) \(unit), confirmed, \(source)", bundle: .module)
    case (true, nil): Text(verbatim: "\(number) \(unit)")
    case (false, let source?): Text("about \(number) \(unit), estimated, \(source)", bundle: .module)
    case (false, nil): Text("about \(number) \(unit), estimated", bundle: .module)
    }
  }
}

extension MeasurementSource {
  public var name: String {
    switch self {
    case .tape: String(localized: "Tape", bundle: .module)
    case .laser: String(localized: "Laser", bundle: .module)
    case .scan: String(localized: "Room scan", bundle: .module)
    case .lidarPhoto: String(localized: "Photo", bundle: .module)
    case .plan: String(localized: "Plan", bundle: .module)
    case .other: String(localized: "Other", bundle: .module)
    }
  }
}
