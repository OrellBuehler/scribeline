import MeasurementInput
import ScribelineStore
import SwiftUI

public struct MeasureAgainView: View {
  private let measurement: MeasuredLength
  @AppStorage("lengthUnit") private var unit = LengthUnit.millimeters

  public init(_ measurement: MeasuredLength) {
    self.measurement = measurement
  }

  public var body: some View {
    MeasurementEditor(draft: MeasurementDraft(replacing: measurement, unit: unit))
  }
}
