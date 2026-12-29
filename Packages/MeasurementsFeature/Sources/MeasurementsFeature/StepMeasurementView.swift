import MeasurementInput
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct StepMeasurementView: View {
  @FetchOne private var item: StepMeasurement?
  @FetchOne private var step: Step?

  public init(_ item: StepMeasurement) {
    _item = FetchOne(wrappedValue: item, StepMeasurement.find(item.id))
    _step = FetchOne(Step.find(item.stepID))
  }

  public var body: some View {
    if let item, let step {
      LinkedMeasurement(item: item, step: step)
    }
  }
}

private struct LinkedMeasurement: View {
  let item: StepMeasurement
  let step: Step
  private var project: ProjectMeasurements
  @State private var draft: MeasurementDraft?

  init(item: StepMeasurement, step: Step) {
    self.item = item
    self.step = step
    project = ProjectMeasurements(step.projectID)
  }

  var body: some View {
    Group {
      if let measurementID = item.measurementID, project.measurements.newest(from: measurementID) != nil {
        MeasurementDetail(id: measurementID, projectID: step.projectID, stepMeasurementID: item.id)
      } else {
        MissingMeasurement(item: item, step: step, measurements: project.measurements.current, draft: $draft)
      }
    }
    .sheet(item: $draft) { MeasurementEditor(draft: $0, stepMeasurementID: item.id) }
  }
}

private struct MissingMeasurement: View {
  let item: StepMeasurement
  let step: Step
  let measurements: [MeasuredLength]
  @Binding var draft: MeasurementDraft?
  @State private var failure: Failure?
  @AppStorage("lengthUnit") private var unit = LengthUnit.millimeters
  @Dependency(\.defaultDatabase) private var database

  private var candidates: [MeasuredLength] {
    measurements.filter { $0.roomID == step.roomID } + measurements.filter { $0.roomID != step.roomID }
  }

  var body: some View {
    List {
      DimensionHero(item.label, value: nil)
        .listRowBackground(Color.surface)
      if !candidates.isEmpty {
        Section {
          ForEach(candidates) { measurement in
            Button { use(measurement) } label: {
              MeasurementRow(measurement.title, value: DimensionValue(measurement))
            }
          }
        } header: {
          Text("Use one you already have", bundle: .module)
        }
        .listRowBackground(Color.surface)
      }
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .navigationTitle(item.label)
    .navigationBarTitleDisplayMode(.inline)
    .mainActionBar {
      Button {
        draft = MeasurementDraft(projectID: step.projectID, roomID: step.roomID, label: item.label, unit: unit)
      } label: {
        Text("Measure", bundle: .module)
      }
    }
    .alert($failure)
  }

  private func use(_ measurement: MeasuredLength) {
    failure = Failure {
      try database.write { db in
        try StepMeasurement.find(item.id).update { $0.measurementID = #bind(measurement.id) }.execute(db)
      }
    }
  }
}
