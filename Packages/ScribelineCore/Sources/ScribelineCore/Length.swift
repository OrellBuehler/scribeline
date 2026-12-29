import Foundation
import StructuredQueries

public struct Length: RawRepresentable, Hashable, Codable, Sendable, QueryBindable {
  public var rawValue: Int

  public init(rawValue: Int) {
    self.rawValue = rawValue
  }

  public init(tenthsOfMillimeter: Int) {
    self.rawValue = tenthsOfMillimeter
  }

  public init?(checking value: Double, in unit: LengthUnit) {
    let tenths = (value * unit.tenthsOfMillimeter).rounded()
    guard let rawValue = Int(exactly: tenths) else { return nil }
    self.rawValue = rawValue
  }

  public init(_ value: Double, _ unit: LengthUnit) {
    self.rawValue = Int((value * unit.tenthsOfMillimeter).rounded())
  }

  public static let zero = Length(rawValue: 0)

  public static func millimeters(_ value: Double) -> Length { Length(value, .millimeters) }
  public static func centimeters(_ value: Double) -> Length { Length(value, .centimeters) }
  public static func meters(_ value: Double) -> Length { Length(value, .meters) }

  public var tenthsOfMillimeter: Int { rawValue }
  public var millimeters: Double { value(in: .millimeters) }
  public var centimeters: Double { value(in: .centimeters) }
  public var meters: Double { value(in: .meters) }

  public func value(in unit: LengthUnit) -> Double {
    Double(rawValue) / unit.tenthsOfMillimeter
  }
}

extension Length: Comparable, AdditiveArithmetic {
  public static func < (lhs: Length, rhs: Length) -> Bool { lhs.rawValue < rhs.rawValue }
  public static func + (lhs: Length, rhs: Length) -> Length { Length(rawValue: lhs.rawValue + rhs.rawValue) }
  public static func - (lhs: Length, rhs: Length) -> Length { Length(rawValue: lhs.rawValue - rhs.rawValue) }
  public static prefix func - (length: Length) -> Length { Length(rawValue: -length.rawValue) }
  public static func * (length: Length, factor: Int) -> Length { Length(rawValue: length.rawValue * factor) }
}

public enum LengthUnit: String, Hashable, Codable, CaseIterable, Sendable {
  case millimeters = "mm"
  case centimeters = "cm"
  case meters = "m"

  public var symbol: String { rawValue }

  public var tenthsOfMillimeter: Double {
    switch self {
    case .millimeters: 10
    case .centimeters: 100
    case .meters: 10_000
    }
  }

  var fractionDigits: ClosedRange<Int> {
    switch self {
    case .millimeters: 0...1
    case .centimeters: 0...2
    case .meters: 2...4
    }
  }
}
