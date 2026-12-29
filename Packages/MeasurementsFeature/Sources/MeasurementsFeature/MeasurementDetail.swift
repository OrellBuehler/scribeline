import MeasurementInput
import ScribelineCore
import ScribelineUI
import SwiftUI

struct MeasurementDetail: View {
  let measurement: MeasuredLength
  let history: [MeasuredLength]
  let room: Room?
  let plan: Plan?
  let photo: Photo?
  let unit: LengthUnit

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.l) {
        DimensionHero(measurement.title, value: DimensionValue(measurement, in: unit))
          .card()

        VStack(alignment: .leading, spacing: Space.m) {
          fact(String(localized: "Measured", bundle: .module), measurement.measuredAt.formatted(date: .abbreviated, time: .shortened))
          if let deviceName = measurement.deviceName {
            fact(String(localized: "Device", bundle: .module), deviceName)
          }
          if let edge = measurement.measuringEdge {
            fact(String(localized: "Measured from", bundle: .module), edge.name)
          }
          if let room { fact(String(localized: "Room", bundle: .module), room.name) }
          if let plan { fact(String(localized: "Plan", bundle: .module), plan.title) }
          if let photo { fact(String(localized: "Photo", bundle: .module), photo.title) }
          if !measurement.note.isEmpty {
            Divider()
            Text(measurement.note).foregroundStyle(.ink)
          }
        }
        .card()

        if !history.isEmpty {
          VStack(alignment: .leading, spacing: 0) {
            Text("Earlier values", bundle: .module)
              .font(.headline)
              .foregroundStyle(.inkSecondary)
            ForEach(history) { older in
              MeasurementRow(
                older.measuredAt.formatted(date: .abbreviated, time: .omitted),
                value: DimensionValue(older, in: unit)
              )
            }
          }
          .card()
        }
      }
      .padding(Space.l)
    }
    .background(.canvas)
  }

  private func fact(_ name: String, _ value: String) -> some View {
    LabeledContent(name, value: value)
      .foregroundStyle(.ink)
  }
}
