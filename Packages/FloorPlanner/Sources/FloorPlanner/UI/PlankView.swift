#if os(iOS)
import ScribelineUI
import SwiftUI

struct PlankView: View {
  @Binding var draft: FloorCoveringDraft
  @FocusState private var isEditing: Bool

  var body: some View {
    Form {
      Section {
        TextField(text: $draft.name, prompt: Text("For example oak laminate", bundle: .module)) {
          Text("Product name", bundle: .module)
        }
        .focused($isEditing)
        .foregroundStyle(.ink)
        .frame(minHeight: TouchTarget.minimum)
        NumberField(
          label: Text("Length", bundle: .module), unit: "mm", example: "1285", text: $draft.boardLength,
          isEditing: $isEditing)
        NumberField(
          label: Text("Width", bundle: .module), unit: "mm", example: "192", text: $draft.boardWidth,
          isEditing: $isEditing)
        NumberField(
          label: Text("Planks per pack", bundle: .module), example: "9", keyboard: .numberPad,
          text: $draft.boardsPerPack, isEditing: $isEditing
        )
        Stepper(value: $draft.reservePercent, in: 0...30) {
          LabeledContent {
            DimensionText(DimensionValue(draft.reservePercent.formatted(), unit: "%"))
          } label: {
            Text("Spare planks", bundle: .module)
              .foregroundStyle(.ink)
          }
        }
        .frame(minHeight: TouchTarget.minimum)
      } header: {
        Text("Printed on the pack", bundle: .module)
      } footer: {
        Text("Spare planks cover wrong cuts and later repairs.", bundle: .module)
      }
      .listRowBackground(Color.surface)

      Section {
        NumberField(
          label: Text("Gap to the wall", bundle: .module), unit: "mm", example: "10", text: $draft.wallGap,
          isEditing: $isEditing)
        NumberField(
          label: Text("Joint offset", bundle: .module), unit: "mm", example: "300", text: $draft.minimumJointOffset,
          isEditing: $isEditing
        )
        NumberField(
          label: Text("Shortest piece", bundle: .module), unit: "mm", example: "300", text: $draft.minimumPieceLength,
          isEditing: $isEditing
        )
        NumberField(
          label: Text("Narrowest row", bundle: .module), unit: "mm", example: "50", text: $draft.minimumRowWidth,
          isEditing: $isEditing
        )
      } header: {
        Text("Laying rules", bundle: .module)
      } footer: {
        Text("These values suit most laminate. The instructions in the pack come first.", bundle: .module)
      }
      .listRowBackground(Color.surface)
    }
    .scrollContentBackground(.hidden)
    .scrollDismissesKeyboard(.interactively)
    .background(.canvas)
    .navigationTitle(Text("Planks", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        Button {
          isEditing = false
        } label: {
          Text("Done", bundle: .module)
        }
      }
    }
  }
}

private struct NumberField: View {
  let label: Text
  var unit = ""
  let example: String
  var keyboard = UIKeyboardType.decimalPad
  @Binding var text: String
  let isEditing: FocusState<Bool>.Binding
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let layout =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs)) : AnyLayout(HStackLayout(spacing: Space.m))
    layout {
      label
        .foregroundStyle(.ink)
        .accessibilityHidden(true)
        .layoutPriority(1)
      HStack(spacing: Space.s) {
        TextField(text: $text, prompt: Text(verbatim: example)) { label }
          .focused(isEditing)
          .keyboardType(keyboard)
          .multilineTextAlignment(.trailing)
          .font(.title3.weight(.semibold).monospacedDigit())
          .foregroundStyle(.ink)
          .frame(minWidth: 80)
        if !unit.isEmpty {
          Text(verbatim: unit)
            .foregroundStyle(.inkSecondary)
            .fixedSize()
        }
      }
    }
    .frame(minHeight: TouchTarget.minimum)
  }
}
#endif
