import MeasurementInput
import ScribelineStore
import ScribelineUI
import SwiftUI

struct MeasurementDetail: View {
  let id: MeasuredLength.ID
  let stepMeasurementID: StepMeasurement.ID?
  private var project: ProjectMeasurements

  @State private var draft: MeasurementDraft?
  @State private var asksToDelete = false
  @State private var failure: Failure?
  @AppStorage("lengthUnit") private var unit = LengthUnit.millimeters
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss

  init(id: MeasuredLength.ID, projectID: Project.ID, stepMeasurementID: StepMeasurement.ID? = nil) {
    self.id = id
    self.stepMeasurementID = stepMeasurementID
    project = ProjectMeasurements(projectID)
  }

  var body: some View {
    if let measurement = project.measurements.newest(from: id) {
      content(measurement, history: project.measurements.replaced(by: measurement))
    }
  }

  private func content(_ measurement: MeasuredLength, history: [MeasuredLength]) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.l) {
        DimensionHero(measurement.title, value: DimensionValue(measurement))
          .card()
        facts(measurement).card()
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
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItemGroup(placement: .secondaryAction) {
        if measurement.source.isTypedIn {
          Button { draft = MeasurementDraft(editing: measurement, unit: unit) } label: {
            Label { Text("Edit", bundle: .module) } icon: { Image(systemName: "pencil") }
          }
        }
        if let stepMeasurementID {
          Button { unlink(stepMeasurementID) } label: {
            Label { Text("Choose another measurement", bundle: .module) } icon: { Image(systemName: "arrow.left.arrow.right") }
          }
        }
        Button(role: .destructive) { asksToDelete = true } label: {
          Label { Text("Delete", bundle: .module) } icon: { Image(systemName: "trash") }
        }
      }
    }
    .mainActionBar {
      Button { draft = MeasurementDraft(replacing: measurement, unit: unit) } label: {
        if measurement.status == .estimated {
          Text("Confirm with tape or laser", bundle: .module)
        } else {
          Text("Measure again", bundle: .module)
        }
      }
    }
    .sheet(item: $draft) { MeasurementEditor(draft: $0) }
    .confirmationDialog(
      Text("Delete this measurement?", bundle: .module),
      isPresented: $asksToDelete,
      titleVisibility: .visible
    ) {
      Button(role: .destructive) { delete(measurement) } label: { Text("Delete", bundle: .module) }
    } message: {
      if !history.isEmpty {
        Text("The earlier value counts again.", bundle: .module)
      }
    }
    .alert($failure)
  }

  private func facts(_ measurement: MeasuredLength) -> some View {
    VStack(alignment: .leading, spacing: Space.m) {
      fact(
        String(localized: "Date", bundle: .module),
        measurement.measuredAt.formatted(date: .abbreviated, time: .shortened)
      )
      if let deviceName = measurement.deviceName {
        fact(String(localized: "Device", bundle: .module), deviceName)
      }
      if let edge = measurement.measuringEdge {
        fact(String(localized: "Measured from", bundle: .module), edge.name)
      }
      if let room = project.rooms.first(where: { $0.id == measurement.roomID }) {
        fact(String(localized: "Room", bundle: .module), room.name)
      }
      if let plan = project.plans.first(where: { $0.id == measurement.planID }) {
        fact(String(localized: "Plan", bundle: .module), plan.title)
      }
      if !measurement.note.isEmpty {
        Text(measurement.note)
          .foregroundStyle(.ink)
          .textSelection(.enabled)
      }
      if let photo = project.photos.first(where: { $0.id == measurement.photoID }) {
        StoredPhoto(photo: photo)
      }
    }
  }

  private func fact(_ name: String, _ value: String) -> some View {
    LabeledContent(name, value: value)
      .foregroundStyle(.ink)
  }

  private func unlink(_ stepMeasurementID: StepMeasurement.ID) {
    failure = Failure {
      try database.write {
        try StepMeasurement.find(stepMeasurementID).update { $0.measurementID = #bind(nil) }.execute($0)
      }
    }
  }

  private func delete(_ measurement: MeasuredLength) {
    failure = Failure {
      try database.write { try MeasuredLength.find(measurement.id).delete().execute($0) }
    }
    if failure == nil { dismiss() }
  }
}

private struct StoredPhoto: View {
  let photo: Photo
  @State private var image: UIImage?
  @State private var isMissing = false
  @Dependency(\.defaultDatabase) private var database

  var body: some View {
    Group {
      if let image {
        Image(uiImage: image)
          .resizable()
          .scaledToFit()
          .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
      } else if isMissing {
        Label { Text("The photo is not on this device yet", bundle: .module) } icon: { Image(systemName: "icloud") }
          .font(.footnote)
          .foregroundStyle(.inkSecondary)
      } else {
        ProgressView().frame(maxWidth: .infinity, minHeight: 120)
      }
    }
    .accessibilityLabel(photo.title)
    .task(id: photo.fileID) {
      let url = try? await database.fileURL(for: photo.fileID)
      image = await url
        .flatMap { UIImage(contentsOfFile: $0.path(percentEncoded: false)) }?
        .byPreparingThumbnail(ofSize: CGSize(width: 1200, height: 1200))
      isMissing = image == nil
    }
  }
}
