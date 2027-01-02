import PlanData
import ScribelineStore
import ScribelineUI
import SwiftUI

struct ScalePanel: View {
  let model: PlanViewerModel

  var body: some View {
    PlanPanel {
      switch model.setup.step {
      case .referenceLine:
        PanelText(
          title: Text("Distance 1 of 2", bundle: .module),
          message: Text(
            "Pick a long distance you know, such as a wall with its length on the plan. Move the plan until the cross sits on one end.",
            bundle: .module)
        )
        points
      case .checkLine:
        PanelText(
          title: Text("Distance 2 of 2", bundle: .module),
          message: Text("Confirm with another known distance. Best is one that runs the other way.", bundle: .module)
        )
        points
      case .referenceLength, .checkLength:
        LengthEntry(onEnter: model.enterScaleLength, onUndo: model.undoScalePoint)
          .id(model.setup.step)
      case .confirmed:
        confirmed
      case .mismatch:
        mismatch
      }
    }
    .sensoryFeedback(trigger: model.setup.step) { _, step in
      switch step {
      case .confirmed: .success
      case .mismatch: .error
      default: nil
      }
    }
  }

  private var points: some View {
    PointButtons(
      hasStart: model.setup.draft.start != nil,
      onPlace: model.placeScalePoint,
      onUndo: model.undoScalePoint
    )
  }

  @ViewBuilder private var confirmed: some View {
    PanelText(
      title: Text("Scale confirmed", bundle: .module),
      message: Text("Both distances agree within \(percent). You can measure on this plan now.", bundle: .module)
    )
    Button {
      model.start(.measure)
    } label: {
      Text("Measure", bundle: .module)
    }
  }

  @ViewBuilder private var mismatch: some View {
    if let scale = model.setup.scale, let check = scale.check, let expected = scale.expectedCheckLength {
      PanelText(
        title: Text("The two distances do not match", bundle: .module),
        message: Text(
          "By the first distance the second one should be \(meters(expected)), but you entered \(meters(check.length)). Check both points and numbers. A stretched print or a photo taken at an angle also causes this.",
          bundle: .module
        )
      )
    }
    Button(action: model.repeatCheck) { Text("Measure second distance again", bundle: .module) }
    Button(action: model.startScaleOver) { Text("Start over", bundle: .module) }
      .buttonStyle(.sideAction)
  }

  private func meters(_ length: Length) -> String {
    let number = length.meters.formatted(.number.precision(.fractionLength(2)).grouping(.never))
    return "\(number)\u{00A0}\(LengthUnit.meters.symbol)"
  }

  private var percent: String {
    let deviation = model.setup.scale?.deviation ?? 0
    return max(deviation, 0.001).formatted(.percent.precision(.fractionLength(0...1)).rounded(rule: .up))
  }
}

private struct LengthEntry: View {
  let onEnter: (Length) -> Void
  let onUndo: () -> Void
  @State private var text = ""
  @AppStorage("plans.lengthUnit") private var unit = LengthUnit.meters
  @FocusState private var isFocused: Bool

  private var length: Length? {
    Length(parsing: text, defaultUnit: unit).flatMap { $0 > .zero ? $0 : nil }
  }

  var body: some View {
    Text("How long is it in reality?", bundle: .module)
      .font(.headline)
      .foregroundStyle(.ink)
    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
      TextField(text: $text, prompt: Text(verbatim: "0").foregroundStyle(.mark)) {
        Text("Length", bundle: .module)
      }
      .keyboardType(.decimalPad)
      .focused($isFocused)
      .font(.system(.largeTitle, weight: .semibold))
      .monospacedDigit()
      .foregroundStyle(.ink)
      Menu {
        Picker(selection: $unit) {
          ForEach(LengthUnit.allCases, id: \.self) { unit in
            Text(verbatim: unit.symbol)
          }
        } label: {
          Text("Unit", bundle: .module)
        }
      } label: {
        HStack(spacing: Space.xs) {
          Text(verbatim: unit.symbol).font(.title.weight(.medium))
          Image(systemName: "chevron.up.chevron.down").imageScale(.small)
        }
        .foregroundStyle(.inkSecondary)
        .frame(minWidth: TouchTarget.minimum, minHeight: TouchTarget.minimum)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("Unit", bundle: .module))
      .accessibilityValue(Text(verbatim: unit.symbol))
    }
    .onAppear { isFocused = true }
    HStack(spacing: Space.s) {
      UndoButton(label: Text("Undo second point", bundle: .module), action: onUndo)
      Button {
        if let length { onEnter(length) }
      } label: {
        Text("Continue", bundle: .module)
      }
      .disabled(length == nil)
    }
  }
}
