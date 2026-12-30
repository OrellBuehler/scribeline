import Foundation
import ScribelineStore

public struct LengthEntry: Equatable, Sendable {
  public struct LaserValue: Equatable, Sendable {
    public let length: Length
    public let edge: MeasuringEdge?
    public let deviceName: String?

    public init(length: Length, edge: MeasuringEdge?, deviceName: String?) {
      self.length = length
      self.edge = edge
      self.deviceName = deviceName
    }
  }

  public enum Problem: Error, Equatable, Sendable {
    case empty, unreadable, outOfRange
  }

  public static let shortest = Length(tenthsOfMillimeter: 1)
  public static let longest = Length.meters(1000)

  private var typedText = ""
  private var chosenUnit: LengthUnit
  private let locale: Locale
  private var prefilled: Length?
  public private(set) var laserValue: LaserValue?

  public init(_ length: Length? = nil, unit: LengthUnit, locale: Locale = .current) {
    chosenUnit = unit
    self.locale = locale
    prefilled = length
    if let length { typedText = length.plainText(in: unit, locale: locale) }
  }

  public var text: String {
    get { typedText }
    set {
      guard newValue != typedText else { return }
      typedText = newValue
      prefilled = nil
      laserValue = nil
    }
  }

  public var unit: LengthUnit {
    get { chosenUnit }
    set {
      chosenUnit = newValue
      if let known { typedText = known.plainText(in: newValue, locale: locale) }
    }
  }

  public var result: Result<Length, Problem> {
    if let known { return .success(known) }
    guard typedText.contains(where: { !$0.isWhitespace }) else { return .failure(.empty) }
    guard let length = Length(parsing: typedText, defaultUnit: chosenUnit) else { return .failure(.unreadable) }
    guard length > .zero, length <= Self.longest else { return .failure(.outOfRange) }
    return .success(length)
  }

  public mutating func take(_ value: LaserValue) {
    typedText = value.length.plainText(in: chosenUnit, locale: locale)
    laserValue = value
  }

  mutating func forgetLaser() {
    prefilled = known
    laserValue = nil
  }

  private var known: Length? { laserValue?.length ?? prefilled }
}

extension Length {
  public func plainText(in unit: LengthUnit, locale: Locale = .current) -> String {
    value(in: unit).formatted(.number.grouping(.never).precision(.fractionLength(0...4)).locale(locale))
  }
}
