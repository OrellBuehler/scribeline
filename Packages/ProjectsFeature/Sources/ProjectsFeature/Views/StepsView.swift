import ScribelineStore
import ScribelineUI
import SwiftUI

struct StepsView: View {
  let projectID: Project.ID

  @Fetch private var contents: ProjectContents.Value
  @Dependency(\.defaultDatabase) private var database
  @State private var editMode = EditMode.inactive
  @State private var isAdding = false
  @State private var deleting: Step?

  init(projectID: Project.ID) {
    self.projectID = projectID
    _contents = Fetch(
      wrappedValue: ProjectContents.Value(),
      ProjectContents(projectID: projectID),
      animation: .default
    )
  }

  private var checklist: Checklist { contents.checklist }

  var body: some View {
    List {
      ForEach(checklist.steps) { step in
        NavigationLink(value: step) {
          StepRow(
            step.title,
            detail: detail(of: step),
            value: contents.onlyMeasurement(of: step)
              .flatMap { contents.measurement(for: $0) }
              .map { DimensionValue($0) },
            state: checklist.state(of: step),
            isFirst: step.id == checklist.steps.first?.id,
            isLast: step.id == checklist.steps.last?.id
          )
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .listRowSeparator(.hidden)
        .listRowInsets(.vertical, 0)
        .listRowBackground(Color.surface)
        .swipeActions {
          Button(localized("Delete"), systemImage: "trash") { deleting = step }
            .tint(.red)
        }
      }
      .onMove(perform: move)
    }
    .environment(\.editMode, $editMode)
    .environment(\.defaultMinListRowHeight, 0)
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .overlay {
      if checklist.steps.isEmpty, contents.project != nil {
        ContentUnavailableView(
          localized("No steps yet"),
          systemImage: "checklist",
          description: Text(localized("Add what has to be done, in the order you will do it."))
        )
      }
    }
    .navigationTitle(localized("Steps"))
    .toolbar {
      if editMode.isEditing {
        ToolbarItem(placement: .confirmationAction) {
          Button(localized("Done"), systemImage: "checkmark") { withAnimation { editMode = .inactive } }
        }
      } else {
        if checklist.steps.count > 1 {
          ToolbarItem(placement: .primaryAction) {
            Button(localized("Reorder"), systemImage: "arrow.up.arrow.down") { withAnimation { editMode = .active } }
          }
        }
        ToolbarItem(placement: .primaryAction) {
          Button(localized("Add a step"), systemImage: "plus") { isAdding = true }
        }
      }
    }
    .sheet(isPresented: $isAdding) {
      StepEditor(projectID: projectID, step: nil, contents: contents)
    }
    .deletesStep($deleting)
  }

  private func detail(of step: Step) -> String? {
    if !step.isDone, let earlier = checklist.missing(for: step.id).last {
      return localized("After: \(earlier.title)")
    }
    return contents.rooms.count > 1 ? contents.room(of: step)?.name : nil
  }

  private func move(from source: IndexSet, to destination: Int) {
    var ids = checklist.steps.map(\.id)
    ids.move(fromOffsets: source, toOffset: destination)
    withErrorReporting {
      try database.write { [ids] in try Step.reorder(ids, in: $0) }
    }
  }
}
