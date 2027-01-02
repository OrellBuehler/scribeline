import Diagnostics
import ScribelineStore
import ScribelineUI
import SwiftUI

struct NewProjectView: View {
  let onCreate: (Project) -> Void

  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var textSize
  @State private var kind = ProjectKind.floor
  @State private var name = ""
  @State private var roomName = ""

  var body: some View {
    NavigationStack {
      Form {
        Section(localized("What are you building?")) {
          Grid(horizontalSpacing: Space.m, verticalSpacing: Space.m) {
            ForEach(tileRows, id: \.self) { row in
              GridRow {
                ForEach(row, id: \.self) { kind in
                  KindTile(kind: kind, isSelected: kind == self.kind) { self.kind = kind }
                }
              }
            }
          }
          .fixedSize(horizontal: false, vertical: true)
          .listRowInsets(EdgeInsets())
          .listRowBackground(Color.clear)
        }
        Section {
          TextField(localized("Name"), text: $name, prompt: Text(kind.title))
          TextField(localized("Room"), text: $roomName, prompt: Text(localized("Room, for example living room")))
        } footer: {
          Text(localized("You can add more rooms later."))
        }
        .listRowBackground(Color.surface)
      }
      .scrollContentBackground(.hidden)
      .background(.canvas)
      .navigationTitle(localized("New project"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(localized("Cancel"), systemImage: "xmark", role: .cancel) { dismiss() }
        }
      }
      .mainActionBar {
        Button(localized("Create project"), action: create)
      }
    }
  }

  private var tileRows: [[ProjectKind]] {
    let kinds = ProjectKind.allCases
    let columns = textSize > .xLarge ? 1 : 2
    return stride(from: 0, to: kinds.count, by: columns).map { Array(kinds[$0..<min($0 + columns, kinds.count)]) }
  }

  private func create() {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let roomName = roomName.trimmingCharacters(in: .whitespacesAndNewlines)
    withErrorReporting {
      let project = try database.write {
        try Project.create(name: name.isEmpty ? kind.title : name, kind: kind, roomName: roomName, in: $0)
      }
      Log.projects.info("project created, \(kind)")
      dismiss()
      onCreate(project)
    }
  }
}

private struct KindTile: View {
  let kind: ProjectKind
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: Space.s) {
        Image(systemName: kind.symbol)
          .font(.title2)
          .frame(height: 32)
          .accessibilityHidden(true)
        Text(kind.title)
          .font(.headline)
          .multilineTextAlignment(.leading)
        Text(detail)
          .font(.footnote)
          .foregroundStyle(.inkSecondary)
      }
      .foregroundStyle(.ink)
      .frame(maxHeight: .infinity, alignment: .top)
      .card()
      .overlay {
        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
          .strokeBorder(isSelected ? Color.action : .hairline, lineWidth: isSelected ? 3 : 1)
      }
      .contentShape(.rect(cornerRadius: Radius.card))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var detail: String {
    ProjectTemplate.template(for: kind).map { localized("\($0.steps.count) steps") } ?? localized("Your own steps")
  }
}
