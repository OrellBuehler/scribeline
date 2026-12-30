import ScribelineStore
import ScribelineUI
import SwiftUI

struct ProjectEditor: View {
  let project: Project

  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var name: String
  @State private var notes: String

  init(project: Project) {
    self.project = project
    _name = State(initialValue: project.name)
    _notes = State(initialValue: project.notes)
  }

  private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

  var body: some View {
    NavigationStack {
      Form {
        Section(localized("Name")) {
          TextField(localized("Name"), text: $name)
        }
        .listRowBackground(Color.surface)
        Section(localized("Notes")) {
          TextField(localized("Notes"), text: $notes, axis: .vertical)
            .lineLimit(4...)
        }
        .listRowBackground(Color.surface)
      }
      .scrollContentBackground(.hidden)
      .background(.canvas)
      .navigationTitle(localized("Edit project"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(localized("Cancel"), systemImage: "xmark", role: .cancel) { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(localized("Save"), systemImage: "checkmark", action: save)
            .disabled(trimmedName.isEmpty)
        }
      }
    }
  }

  private func save() {
    withErrorReporting {
      try database.write { [trimmedName, notes] db in
        try Project.find(project.id).update {
          $0.name = trimmedName
          $0.notes = notes
        }
        .execute(db)
      }
      dismiss()
    }
  }
}
