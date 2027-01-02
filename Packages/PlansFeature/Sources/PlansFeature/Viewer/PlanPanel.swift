import PlanData
import ScribelineStore
import ScribelineUI
import SwiftUI

struct PlanPanel<Content: View>: View {
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      content
    }
    .card()
    .compositingGroup()
    .shadow(color: .black.opacity(0.12), radius: 16, y: 4)
    .frame(maxWidth: verticalSizeClass == .compact ? 340 : 520)
    .frame(maxWidth: .infinity, alignment: verticalSizeClass == .compact ? .trailing : .center)
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
  }
}

struct PanelText: View {
  let title: Text
  let message: Text

  var body: some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      title
        .font(.headline)
        .foregroundStyle(.ink)
      message
        .font(.subheadline)
        .foregroundStyle(.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }
}

struct UndoButton: View {
  let label: Text
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "arrow.uturn.backward")
    }
    .buttonStyle(.sideAction)
    .frame(minWidth: 72)
    .fixedSize(horizontal: true, vertical: false)
    .accessibilityLabel(label)
  }
}

struct PointButtons: View {
  let hasStart: Bool
  let onPlace: () -> Void
  let onUndo: () -> Void

  var body: some View {
    HStack(spacing: Space.s) {
      if hasStart {
        UndoButton(label: Text("Undo first point", bundle: .module), action: onUndo)
      }
      Button(action: onPlace) {
        hasStart ? Text("Set second point", bundle: .module) : Text("Set first point", bundle: .module)
      }
    }
  }
}

struct MeasurePanel: View {
  let model: PlanViewerModel
  @State private var isNaming = false
  @State private var label = ""

  var body: some View {
    PlanPanel {
      if model.draft.start == nil {
        PanelText(
          title: Text("Measure a distance", bundle: .module),
          message: Text("Move the plan until the cross sits on the first point.", bundle: .module)
        )
      } else {
        VStack(alignment: .leading, spacing: Space.s) {
          HStack(alignment: .firstTextBaseline) {
            DimensionText(model.liveValue, size: .large)
            Spacer(minLength: Space.s)
            if let value = model.liveValue {
              SourceLabel(value)
                .accessibilityHidden(true)
            }
          }
          DimensionLine(isConfirmed: false, isActive: model.draft.end == nil)
        }
        .accessibilityElement(children: .combine)
      }
      if model.draft.end == nil {
        PointButtons(
          hasStart: model.draft.start != nil,
          onPlace: model.placeMeasurePoint,
          onUndo: model.undoMeasurePoint
        )
      } else {
        HStack(spacing: Space.s) {
          UndoButton(label: Text("Undo second point", bundle: .module), action: model.undoMeasurePoint)
          Button {
            label = ""
            isNaming = true
          } label: {
            Text("Save", bundle: .module)
          }
        }
      }
    }
    .alert(Text("What did you measure?", bundle: .module), isPresented: $isNaming) {
      TextField(text: $label) { Text("For example window wall", bundle: .module) }
      Button {
        model.saveMeasurement(label: label)
      } label: {
        Text("Save", bundle: .module)
      }
      Button(role: .cancel) {
      } label: {
        Text("Cancel", bundle: .module)
      }
    } message: {
      Text("It is saved as an estimate. Measure on site before you cut.", bundle: .module)
    }
  }
}

struct PinPanel: View {
  let model: PlanViewerModel
  @State private var isChoosing = false

  var body: some View {
    PlanPanel {
      PanelText(
        title: Text("Pin a step", bundle: .module),
        message: Text("Move the plan until the cross sits on the spot where the work happens.", bundle: .module)
      )
      Button {
        isChoosing = true
      } label: {
        Text("Choose step", bundle: .module)
      }
    }
    .sheet(isPresented: $isChoosing) {
      StepPicker(steps: model.contents.steps, pinned: Set(model.contents.pins.map(\.stepID))) { step in
        isChoosing = false
        model.pin(step.id)
      }
    }
  }
}

struct StepPicker: View {
  let steps: [Step]
  let pinned: Set<Step.ID>
  let onChoose: (Step) -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      List(steps) { step in
        Button {
          onChoose(step)
        } label: {
          HStack(spacing: Space.m) {
            Image(systemName: step.isDone ? "checkmark.circle.fill" : "circle")
              .foregroundStyle(step.isDone ? .action : .mark)
              .accessibilityLabel(
                step.isDone ? Text("Done", bundle: .module) : Text("Open", bundle: .module)
              )
            VStack(alignment: .leading, spacing: 2) {
              Text(verbatim: step.title)
                .foregroundStyle(.ink)
              if pinned.contains(step.id) {
                Text("Already pinned here, moves to the new spot", bundle: .module)
                  .font(.subheadline)
                  .foregroundStyle(.inkSecondary)
              }
            }
          }
          .frame(maxWidth: .infinity, minHeight: TouchTarget.minimum, alignment: .leading)
          .contentShape(.rect)
        }
        .listRowBackground(Color.surface)
      }
      .scrollContentBackground(.hidden)
      .background(.canvas)
      .overlay {
        if steps.isEmpty {
          ContentUnavailableView {
            Label {
              Text("No steps yet", bundle: .module)
            } icon: {
              Image(systemName: "checklist")
            }
          } description: {
            Text("Add steps to the project first, then pin them to the plan.", bundle: .module)
          }
        }
      }
      .navigationTitle(Text("Choose step", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
    }
    .buttonStyle(.automatic)
    .presentationDetents([.medium, .large])
  }
}
