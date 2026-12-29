import MeasurementInput
import ScribelineCore
import ScribelineStore
import ScribelineUI
import SQLiteData
import SwiftUI

public struct MeasurementsView: View {
  private struct Editing: Identifiable {
    let id = UUID()
    let title: String
    let draft: MeasurementDraft
  }

  private let projectID: Project.ID
  private let laser: LaserConnection
  @FetchAll private var measurements: [MeasuredLength]
  @FetchAll private var rooms: [Room]
  @FetchAll private var plans: [Plan]
  @FetchAll private var photos: [Photo]
  @State private var editing: Editing?
  @State private var deleting: MeasuredLength?
  @State private var failure: String?
  @AppStorage("lengthUnit") private var unit = LengthUnit.millimeters
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss

  public init(projectID: Project.ID) {
    self.projectID = projectID
    laser = .shared
    _measurements = FetchAll(
      MeasuredLength.where { $0.projectID.eq(projectID) }.order { $0.measuredAt.desc() }
    )
    _rooms = FetchAll(Room.where { $0.projectID.eq(projectID) }.order(by: \.position))
    _plans = FetchAll(Plan.where { $0.projectID.eq(projectID) }.order(by: \.title))
    _photos = FetchAll(Photo.where { $0.projectID.eq(projectID) }.order { $0.takenAt.desc() })
  }

  public var body: some View {
    MeasurementList(measurements: measurements, rooms: rooms, unit: unit)
      .navigationTitle(Text("Measurements", bundle: .module))
      .toolbar {
        ToolbarItem(placement: .secondaryAction) {
          Picker(selection: $unit) {
            ForEach(LengthUnit.allCases, id: \.self) { unit in
              Text(verbatim: unit.symbol).tag(unit)
            }
          } label: {
            Text("Show lengths in", bundle: .module)
          }
        }
      }
      .mainActionBar {
        Button {
          editing = Editing(
            title: String(localized: "New measurement", bundle: .module),
            draft: MeasurementDraft(projectID: projectID, unit: unit)
          )
        } label: {
          Text("Add a measurement", bundle: .module)
        }
      }
      .navigationDestination(for: MeasuredLength.ID.self) { id in
        detail(id)
      }
  }
}
