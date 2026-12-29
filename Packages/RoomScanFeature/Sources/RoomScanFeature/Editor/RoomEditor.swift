import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

struct RoomEditor: View {
  let model: RoomPlanModel
  let measure: (MeasuredLength) -> AnyView

  @State private var viewport: PlanViewport?
  @State private var size = CGSize.zero
  @State private var measured: MeasuredLength?
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      EditorCanvas(model: model, viewport: $viewport, size: $size)
        .overlay(alignment: .top) { notices }
        .safeAreaInset(edge: .bottom, spacing: 0) { SelectionPanel(model: model) { measured = $0 } }
        .background(.surface)
        .navigationTitle(Text("Edit the plan", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $measured, onDismiss: model.endMeasuring) { measure($0) }
    }
    .onDisappear {
      model.selection = nil
      model.clearProblem()
    }
  }

  @ViewBuilder private var notices: some View {
    VStack(spacing: Space.s) {
      if let problem = model.problem {
        let message = problem.message(in: model.draft)
        Callout(.stop, title: message.title, message: message.details)
      }
      PlanWarnings(model: model)
      if model.saveFailed {
        Callout(.stop, title: text("Not saved"), message: text("The last change could not be stored on this device."))
      }
    }
    .padding(Space.l)
    .allowsHitTesting(false)
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    ToolbarItemGroup(placement: .topBarLeading) {
      Button(action: model.undo) {
        Label { Text("Undo", bundle: .module) } icon: { Image(systemName: "arrow.uturn.backward") }
      }
      .disabled(!model.canUndo)
      Button(action: model.redo) {
        Label { Text("Redo", bundle: .module) } icon: { Image(systemName: "arrow.uturn.forward") }
      }
      .disabled(!model.canRedo)
    }
    ToolbarItemGroup(placement: .secondaryAction) {
      Button { model.edit { draft throws(RoomEditError) in try draft.squareUp() } } label: {
        Label { Text("Make corners square", bundle: .module) } icon: { Image(systemName: "square.dashed") }
      }
      Button { viewport = nil } label: {
        Label { Text("Show the whole room", bundle: .module) } icon: {
          Image(systemName: "arrow.up.left.and.arrow.down.right")
        }
      }
    }
    ToolbarItem(placement: .confirmationAction) {
      Button { dismiss() } label: { Text("Done", bundle: .module) }
    }
  }
}

private struct EditorCanvas: View {
  let model: RoomPlanModel
  @Binding var viewport: PlanViewport?
  @Binding var size: CGSize

  @State private var drag: Drag?
  @State private var pinchStart: PlanViewport?
  @GestureState private var isDragging = false
  @GestureState private var isPinching = false
  @ScaledMetric(relativeTo: .footnote) private var textSize = 14.0

  private enum Drag {
    case moving(PlanSelection, from: Vec2)
    case panning(from: PlanViewport, at: Vec2)
  }

  private var current: PlanViewport {
    viewport ?? PlanViewport(
      fitting: model.draft.bounds, in: Vec2(size), padding: PlanArt.margin(textSize: textSize) + Space.s
    )
  }

  var body: some View {
    RoomPlanDrawing(
      state: model.state, viewport: current, selection: model.selection, showsHandles: true, textSize: textSize
    )
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
    .contentShape(.rect)
    .onTapGesture { model.selection = hit($0) }
    .gesture(dragging.simultaneously(with: pinching))
    .onChange(of: isDragging) { if !isDragging { endDrag() } }
    .onChange(of: isPinching) { if !isPinching { pinchStart = nil } }
    .accessibilityLabel(Text("Plan of the room", bundle: .module))
    .accessibilityChildren { elements }
  }

  private var elements: some View {
    ForEach(model.draft.walls) { wall in
      element(.wall(wall.id), name: PlanLabels.text(for: .wallLength(wall.id), in: model.draft))
      ForEach(wall.openings) { element(.opening($0.id), name: PlanLabels.opening($0.id, in: model.draft)) }
      element(.corner(wall.id), name: model.draft.cornerName(wall.id))
    }
  }

  @ViewBuilder private func element(_ target: PlanSelection, name: String) -> some View {
    let button = Button { model.selection = target } label: { Text(verbatim: name) }
      .accessibilityAddTraits(model.selection == target ? .isSelected : [])
    if case .corner = target {
      button
    } else {
      button.accessibilityAdjustableAction { model.nudge(target, by: $0 == .increment ? 10 : -10) }
    }
  }

  private func hit(_ location: CGPoint) -> PlanSelection? {
    model.draft.selection(at: current.toPlan(Vec2(location)), tolerance: 26 / current.scale)
  }

  private var dragging: some Gesture {
    DragGesture(minimumDistance: 4)
      .updating($isDragging) { _, isDragging, _ in isDragging = true }
      .onChanged { value in
        guard !isPinching else { return }
        let point = Vec2(value.location)
        let start = drag ?? begin(value)
        drag = start
        switch start {
        case .moving(let target, let from):
          model.drag(target, from: from, to: current.toPlan(point), tolerance: 10 / current.scale)
        case .panning(let origin, let from):
          viewport = origin.panned(by: point - from)
        }
      }
  }

  private var pinching: some Gesture {
    MagnifyGesture()
      .updating($isPinching) { _, isPinching, _ in isPinching = true }
      .onChanged { value in
        if pinchStart == nil {
          model.cancelDrag()
          drag = nil
        }
        let start = pinchStart ?? current
        pinchStart = start
        viewport = start.zoomed(by: value.magnification, around: Vec2(value.startLocation), limits: 0.005...2)
      }
  }

  private func begin(_ value: DragGesture.Value) -> Drag {
    let view = current
    viewport = view
    let isStart = Vec2(value.translation).length < 24
    if isStart, let target = model.selection, hit(value.startLocation) == target {
      return .moving(target, from: view.toPlan(Vec2(value.startLocation)))
    }
    return .panning(from: view, at: Vec2(value.location))
  }

  private func endDrag() {
    model.endDrag()
    drag = nil
  }
}

extension RoomDraft {
  func cornerName(_ id: UUID) -> String {
    guard let i = index(of: id) else { return "" }
    let before = (i + corners.count - 1) % corners.count
    return text("Corner between wall \(PlanLabels.letter(before)) and wall \(PlanLabels.letter(i))")
  }
}
