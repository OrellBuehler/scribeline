import MeasurementInput
import ScribelineCore
import ScribelineUI
import SwiftUI

struct MeasurementList: View {
  struct Group: Identifiable {
    let id: Room.ID?
    let name: String?
    let measurements: [MeasuredLength]
  }

  let groups: [Group]
  let estimatedCount: Int
  let unit: LengthUnit

  init(measurements: [MeasuredLength], rooms: [Room], unit: LengthUnit) {
    let current = measurements.current
    let names = Set(rooms.map(\.id))
    let inRooms = rooms.map { room in
      Group(id: room.id, name: room.name, measurements: current.filter { $0.roomID == room.id })
    }
    let elsewhere = Group(id: nil, name: nil, measurements: current.filter { measurement in
      measurement.roomID.map { !names.contains($0) } ?? true
    })
    groups = (inRooms + [elsewhere]).filter { !$0.measurements.isEmpty }
    estimatedCount = current.count { $0.status == .estimated }
    self.unit = unit
  }

  var body: some View {
    List {
      if estimatedCount > 0 {
        Callout(
          .note,
          title: String(localized: "\(estimatedCount) estimated lengths", bundle: .module),
          message: String(localized: "Confirm them with a tape or laser before you cut.", bundle: .module)
        )
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
      }
      ForEach(groups) { group in
        Section {
          ForEach(group.measurements) { measurement in
            NavigationLink(value: measurement.id) {
              MeasurementRow(measurement.title, value: DimensionValue(measurement, in: unit))
            }
          }
        } header: {
          if let name = group.name {
            Text(name)
          } else if groups.count > 1 {
            Text("Without a room", bundle: .module)
          }
        }
        .listRowBackground(Color.surface)
      }
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .overlay {
      if groups.isEmpty {
        ContentUnavailableView {
          Label { Text("No measurements yet", bundle: .module) } icon: { Image(systemName: "ruler") }
        } description: {
          Text("Type in a length, or take it with a laser measure.", bundle: .module)
        }
      }
    }
  }
}

extension DimensionValue {
  init(_ measurement: MeasuredLength, in unit: LengthUnit) {
    self.init(
      measurement.length.plainText(in: unit),
      unit: unit.symbol,
      source: measurement.source.name,
      isConfirmed: measurement.status == .confirmed
    )
  }
}
