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
        Section("Name") {
          TextField("Name", text: $name)
        }
        .listRowBackground(Color.surface)
        Section("Notes") {
          TextField("Notes", text: $notes, axis: .vertical)
            .lineLimit(4...)
        }
        .listRowBackground(Color.surface)
      }
      .scrollContentBackground(.hidden)
      .background(.canvas)
      .navigationTitle("Edit project")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save", systemImage: "checkmark", action: save)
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
