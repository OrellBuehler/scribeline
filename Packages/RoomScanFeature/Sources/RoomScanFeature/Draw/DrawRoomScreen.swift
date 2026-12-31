import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

struct DrawRoomScreen: View {
  let room: Room

  @State private var sketch = RoomSketch()
  @State private var failure: String?
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      Group {
        if sketch.form == .free {
          VStack(spacing: 0) {
            formPicker.padding(Space.l)
            OutlineCanvas(sketch: $sketch)
          }
        } else {
          ScrollView {
            VStack(spacing: Space.l) {
              formPicker
              preview.card()
              fields.card()
            }
            .padding(Space.l)
          }
          .scrollDismissesKeyboard(.interactively)
        }
      }
      .background(.canvas)
      .navigationTitle(Text("Draw the room", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button { dismiss() } label: { Text("Cancel", bundle: .module) }
        }
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button { hideKeyboard() } label: { Text("Done", bundle: .module) }
        }
      }
      .mainActionBar {
        Button(action: save) { Text("Keep this plan", bundle: .module) }
          .disabled(sketch.draft == nil)
      }
      .alert(
        Text("This did not work", bundle: .module),
        isPresented: Binding { failure != nil } set: { if !$0 { failure = nil } }
      ) {
        Button {} label: { Text("OK", bundle: .module) }
      } message: {
        Text(failure ?? "")
      }
    }
  }

  private var formPicker: some View {
    Picker(selection: $sketch.form) {
      Text("Rectangle", bundle: .module).tag(RoomSketch.Form.rectangle)
      Text("L-shape", bundle: .module).tag(RoomSketch.Form.lShape)
      Text("Free", bundle: .module).tag(RoomSketch.Form.free)
    } label: {
      Text("Shape", bundle: .module)
    }
    .pickerStyle(.segmented)
  }

  private var preview: some View {
    SketchPreview(sketch: sketch)
      .frame(height: 220)
      .accessibilityHidden(true)
  }

  private var fields: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(sketch.fields, id: \.self) { field in
        LengthField(
          title: field.title,
          prompt: field == .height ? Length.millimeters(RoomSketch.usualHeight) : nil,
          length: $sketch.lengths[field]
        )
        Divider()
      }
      Toggle(isOn: $sketch.isRough) {
        Text("These are rough guesses", bundle: .module)
          .foregroundStyle(.ink)
      }
      .tint(.green)
      .frame(minHeight: TouchTarget.main)
      Text("Guesses stay marked as estimates until you measure them.", bundle: .module)
        .font(.footnote)
        .foregroundStyle(.inkSecondary)
    }
  }

  private func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
  }

  private func save() {
    guard let state = sketch.state(projectID: room.projectID, roomID: room.id) else { return }
    do {
      try database.write { try RoomPlanStore.create(state, for: room, scan: nil, in: $0) }
      dismiss()
    } catch {
      failure = error.localizedDescription
    }
  }
}

extension RoomSketch.Field {
  var title: String {
    switch self {
    case .width: text("Width")
    case .depth: text("Depth")
    case .cutWidth: text("Width of the missing corner")
    case .cutDepth: text("Depth of the missing corner")
    case .height: text("Ceiling height")
    }
  }
}

private struct SketchPreview: View {
  let sketch: RoomSketch
  @ScaledMetric(relativeTo: .footnote) private var textSize = 13.0

  var body: some View {
    GeometryReader { geometry in
      let state = sketch.state(projectID: UUID(), roomID: UUID()) ?? example
      let viewport = PlanViewport(
        fitting: state.draft.bounds, in: Vec2(geometry.size), padding: PlanArt.margin(textSize: textSize)
      )
      if sketch.draft == nil {
        PlanCanvas(art: PlanArt(state.draft, viewport: viewport))
          .opacity(0.25)
      } else {
        RoomPlanDrawing(state: state, viewport: viewport, textSize: textSize)
      }
    }
  }

  private var example: RoomPlanState {
    var example = RoomSketch()
    example.form = sketch.form
    example.isRough = true
    example.lengths = [.width: .meters(4.8), .depth: .meters(3.6), .cutWidth: .meters(1.8), .cutDepth: .meters(1.2)]
    return example.state(projectID: UUID(), roomID: UUID())!
  }
}

struct LengthField: View {
  let title: String
  var prompt: Length?
  @Binding var length: Length?

  @State private var typed = ""
  @FocusState private var isTyping: Bool
  @AppStorage("lengthUnit") private var unit = LengthUnit.millimeters

  var body: some View {
    HStack(spacing: Space.m) {
      Text(title)
        .foregroundStyle(.ink)
        .accessibilityHidden(true)
      Spacer(minLength: 0)
      TextField(text: $typed, prompt: Text(verbatim: prompt.map { number($0) } ?? "0")) { Text(title) }
        .font(.title3.weight(.semibold))
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .keyboardType(.decimalPad)
        .focused($isTyping)
        .foregroundStyle(isWrong ? .laserText : .ink)
        .frame(maxWidth: 120)
      Text(verbatim: unit.symbol)
        .foregroundStyle(.inkSecondary)
    }
    .frame(minHeight: TouchTarget.main)
    .onChange(of: typed) { length = parsed }
    .onChange(of: unit) { if let length { typed = number(length) } }
    .onChange(of: length, initial: true) {
      guard !isTyping, length != parsed else { return }
      typed = length.map(number) ?? ""
    }
  }

  private var parsed: Length? { Length(parsing: typed, defaultUnit: unit) }
  private var isWrong: Bool { !typed.isEmpty && parsed == nil }

  private func number(_ length: Length) -> String {
    length.value(in: unit).formatted(.number.precision(.fractionLength(0...4)).grouping(.never))
  }
}
