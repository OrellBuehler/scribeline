import ScribelineStore
import ScribelineUI
import SwiftUI

struct StepEditor: View {
  let projectID: Project.ID
  let step: Step?
  let contents: ProjectContents.Value

  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var draft: StepDraft

  init(projectID: Project.ID, step: Step?, contents: ProjectContents.Value) {
    self.projectID = projectID
    self.step = step
    self.contents = contents
    _draft = State(
      initialValue: step.map { StepDraft($0, contents: contents) }
        ?? StepDraft(roomID: contents.rooms.count == 1 ? contents.rooms[0].id : nil)
    )
  }

  private var candidates: [Step] {
    guard let step else { return contents.checklist.steps }
    return contents.checklist.steps.filter { contents.checklist.canRequire($0.id, for: step.id) }
  }

  private var trimmedTitle: String { draft.title.trimmingCharacters(in: .whitespacesAndNewlines) }

  var body: some View {
    NavigationStack {
      Form {
        Section(localized("What to do")) {
          TextField(localized("Title"), text: $draft.title)
          TextField(localized("Instructions"), text: $draft.instructions, axis: .vertical)
            .lineLimit(3...)
        }
        .listRowBackground(Color.surface)
        if !contents.rooms.isEmpty {
          Section {
            Picker(localized("Room"), selection: $draft.roomID) {
              Text(localized("No room")).tag(Room.ID?.none)
              ForEach(contents.rooms) { Text($0.name).tag(Room.ID?.some($0.id)) }
            }
          }
          .listRowBackground(Color.surface)
        }
        Section(localized("Measurements to take")) {
          ForEach($draft.measurements) { $measurement in
            TextField(localized("For example width at the top"), text: $measurement.label)
          }
          .onDelete { draft.measurements.remove(atOffsets: $0) }
          .onMove { draft.measurements.move(fromOffsets: $0, toOffset: $1) }
          Button(localized("Add a measurement"), systemImage: "plus") { draft.measurements.append(.init()) }
        }
        .listRowBackground(Color.surface)
        if !candidates.isEmpty {
          Section(localized("Steps that come first")) {
            NavigationLink {
              RequirementPicker(candidates: candidates, selection: $draft.requiredStepIDs)
            } label: {
              LabeledContent(localized("Waits for"), value: draft.requiredStepIDs.isEmpty ? localized("None") : draft.requiredStepIDs.count.formatted())
            }
          }
          .listRowBackground(Color.surface)
        }
      }
      .scrollContentBackground(.hidden)
      .background(.canvas)
      .navigationTitle(step == nil ? localized("Add a step") : localized("Edit step"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(localized("Cancel"), systemImage: "xmark", role: .cancel) { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(localized("Save"), systemImage: "checkmark", action: save)
            .disabled(trimmedTitle.isEmpty)
        }
      }
    }
  }

  private func save() {
    var draft = draft
    draft.title = trimmedTitle
    withErrorReporting {
      _ = try database.write { [draft] in try Step.save(draft, id: step?.id, projectID: projectID, in: $0) }
      dismiss()
    }
  }
}

private struct RequirementPicker: View {
  let candidates: [Step]
  @Binding var selection: Set<Step.ID>

  var body: some View {
    List(candidates) { step in
      let isSelected = selection.contains(step.id)
      Button {
        if isSelected { selection.remove(step.id) } else { selection.insert(step.id) }
      } label: {
        HStack {
          Text(step.title)
            .foregroundStyle(.ink)
          Spacer(minLength: Space.s)
          if isSelected {
            Image(systemName: "checkmark")
              .foregroundStyle(.ink)
              .accessibilityHidden(true)
          }
        }
        .contentShape(.rect)
      }
      .accessibilityAddTraits(isSelected ? .isSelected : [])
      .listRowBackground(Color.surface)
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .navigationTitle(localized("Waits for"))
  }
}
