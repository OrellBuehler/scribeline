import MeasurementInput
import ScribelineCore
import ScribelineUI
import SQLiteData
import SwiftUI

public struct StepMeasurementView: View {
  private let itemID: StepMeasurement.ID
  @FetchOne private var item: StepMeasurement?
  @FetchOne private var step: Step?

  public init(_ item: StepMeasurement) {
    itemID = item.id
    _item = FetchOne(wrappedValue: item, StepMeasurement.find(item.id))
    _step = FetchOne(Step.find(item.stepID))
  }

  public var body: some View {
    if let item, let step {
      if let measurementID = item.measurementID {
        MeasurementDetail(id: measurementID, projectID: step.projectID)
      } else {
        MissingMeasurement(item: item, step: step)
      }
    }
  }
}

private struct MissingMeasurement: View {
  let item: StepMeasurement
  let step: Step
  let project: ProjectMeasurements
  @State private var draft: MeasurementDraft?
  @State private var failure: Failure?
  @AppStorage("lengthUnit") private var unit = LengthUnit.millimeters
  @Dependency(\.defaultDatabase) private var database

  init(item: StepMeasurement, step: Step) {
    self.item = item
    self.step = step
    project = ProjectMeasurements(step.projectID)
  }

  private var candidates: [MeasuredLength] {
    let current = project.measurements.current
    return current.filter { $0.roomID == step.roomID } + current.filter { $0.roomID != step.roomID }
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
    .sheet(item: $draft) { MeasurementEditor(draft: $0, stepMeasurementID: item.id) }
    .alert($failure)
  }

  private func use(_ measurement: MeasuredLength) {
    failure = Failure {
      try database.write { db in
        try StepMeasurement.find(item.id).update { $0.measurementID = measurement.id }.execute(db)
      }
    }
  }
}
