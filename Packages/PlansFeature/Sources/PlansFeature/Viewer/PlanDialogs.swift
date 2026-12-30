import SwiftUI

struct PlanDialogs: ViewModifier {
  let model: PlanViewerModel
  @Binding var isRenaming: Bool
  @Binding var isConfirmingDelete: Bool
  @State private var title = ""
  @Environment(\.dismiss) private var dismiss

  func body(content: Content) -> some View {
    content
      .alert(
        Text("Something went wrong", bundle: .module),
        isPresented: Binding {
          model.problem != nil
        } set: {
          if !$0 { model.problem = nil }
        },
        presenting: model.problem
      ) { _ in
      } message: { problem in
        Text(verbatim: problem)
      }
      .alert(Text("Rename plan", bundle: .module), isPresented: $isRenaming) {
        TextField(text: $title) { Text("Title", bundle: .module) }
        Button {
          model.rename(to: title)
        } label: {
          Text("Save", bundle: .module)
        }
        Button(role: .cancel) {
        } label: {
          Text("Cancel", bundle: .module)
        }
      }
      .alert(
        Text("Rename measurement", bundle: .module),
        isPresented: Binding {
          model.distanceToRename != nil
        } set: {
          if !$0 { model.distanceToRename = nil }
        },
        presenting: model.distanceToRename
      ) { distance in
        TextField(text: $title) { Text("Name", bundle: .module) }
        Button {
          model.renameMeasurement(distance.id, to: title)
        } label: {
          Text("Save", bundle: .module)
        }
        Button(role: .cancel) {
        } label: {
          Text("Cancel", bundle: .module)
        }
      }
      .onChange(of: model.distanceToRename) { title = model.distanceToRename?.name ?? title }
      .confirmationDialog(
        Text("Delete this plan?", bundle: .module),
        isPresented: $isConfirmingDelete,
        titleVisibility: .visible
      ) {
        Button(role: .destructive) {
          if model.deletePlan() { dismiss() }
        } label: {
          Text("Delete plan", bundle: .module)
        }
      } message: {
        Text("Its markup and pins are deleted too. Measurements stay in the project.", bundle: .module)
      }
      .onChange(of: isRenaming) { title = model.contents.plan?.title ?? "" }
  }
}
