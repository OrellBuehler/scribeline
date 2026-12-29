import MeasurementInput
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct MeasurementsView: View {
  private let projectID: Project.ID
  private var project: ProjectMeasurements
  @State private var newDraft: MeasurementDraft?
  @AppStorage("lengthUnit") private var unit = LengthUnit.millimeters

  public init(projectID: Project.ID) {
    self.projectID = projectID
    project = ProjectMeasurements(projectID)
  }

  public var body: some View {
    MeasurementList(measurements: project.measurements, rooms: project.rooms)
      .navigationTitle(Text("Measurements", bundle: .module))
      .navigationDestination(for: MeasurementLink.self) { link in
        MeasurementDetail(id: link.id, projectID: projectID)
      }
      .mainActionBar {
        Button { newDraft = MeasurementDraft(projectID: projectID, unit: unit) } label: {
          Text("Add a measurement", bundle: .module)
        }
      }
      .sheet(item: $newDraft) { MeasurementEditor(draft: $0) }
  }
}

struct MeasurementLink: Hashable {
  let id: MeasuredLength.ID
}
