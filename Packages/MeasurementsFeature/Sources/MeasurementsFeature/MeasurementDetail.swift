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
  let measureAgain: () -> Void
  let edit: () -> Void
  let delete: () -> Void

  @State private var asksToDelete = false
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.l) {
        DimensionHero(measurement.title, value: DimensionValue(measurement))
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
                value: DimensionValue(older)
              )
            }
          }
          .card()
        }
      }
      .padding(Space.l)
    }
    .background(.canvas)
    .toolbar {
      ToolbarItem(placement: .secondaryAction) {
        Button(action: edit) {
          Label { Text("Edit", bundle: .module) } icon: { Image(systemName: "pencil") }
        }
      }
      ToolbarItem(placement: .secondaryAction) {
        Button(role: .destructive) { asksToDelete = true } label: {
          Label { Text("Delete", bundle: .module) } icon: { Image(systemName: "trash") }
        }
      }
    }
    .confirmationDialog(
      Text("Delete this measurement?", bundle: .module),
      isPresented: $asksToDelete,
      titleVisibility: .visible
    ) {
      Button(role: .destructive) {
        dismiss()
        delete()
      } label: {
        Text("Delete", bundle: .module)
      }
    } message: {
      if !history.isEmpty {
        Text("The earlier value comes back.", bundle: .module)
      }
    }
    .mainActionBar {
      Button(action: measureAgain) {
        if measurement.status == .estimated {
          Text("Confirm with tape or laser", bundle: .module)
        } else {
          Text("Measure again", bundle: .module)
        }
      }
    }
  }

  private func fact(_ name: String, _ value: String) -> some View {
    LabeledContent(name, value: value)
      .foregroundStyle(.ink)
  }
}
