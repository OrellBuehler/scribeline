import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

struct RoomPlanView: View {
  let model: RoomPlanModel
  let room: Room
  let measure: (MeasuredLength) -> AnyView
  let replace: (NewPlan) -> Void

  @State private var showsModel = false
  @State private var isEditing = false
  @State private var measured: MeasuredLength?
  @State private var asksToReplace: NewPlan?

  private var state: RoomPlanState { model.state }

  var body: some View {
    VStack(spacing: 0) {
      Picker(selection: $showsModel) {
        Text("Plan", bundle: .module).tag(false)
        Text("3D", bundle: .module).tag(true)
      } label: {
        Text("View", bundle: .module)
      }
      .pickerStyle(.segmented)
      .padding(.horizontal, Space.l)
      .padding(.vertical, Space.s)
      if showsModel {
        RoomSceneView(draft: state.draft)
          .ignoresSafeArea(edges: .bottom)
      } else {
        plan
      }
    }
    .background(.canvas)
    .toolbar { toolbar }
    .mainActionBar {
      if let next, !showsModel {
        Button { open(next) } label: { Text(verbatim: next.measureTitle(in: state.draft)) }
      }
    }
    .sheet(item: $measured) {
      model.selection = nil
      model.endMeasuring()
    } content: {
      measure($0)
    }
    .fullScreenCover(isPresented: $isEditing) { RoomEditor(model: model, measure: measure) }
    .confirmationDialog(
      Text("Replace this plan?", bundle: .module),
      isPresented: Binding { asksToReplace != nil } set: { if !$0 { asksToReplace = nil } },
      titleVisibility: .visible,
      presenting: asksToReplace
    ) { kind in
      Button(role: .destructive) { replace(kind) } label: { Text("Make a new plan", bundle: .module) }
    } message: { _ in
      Text("The old plan is deleted once you keep the new one. Lengths you measured stay in the project, but no longer belong to a wall.", bundle: .module)
    }
  }

  private var next: MeasurementPlacement? {
    if case .wall(let id) = model.selection { .wallLength(id) } else { state.nextToMeasure }
  }

  private var highlighted: PlanSelection? {
    if case .wallLength(let id) = next { .wall(id) } else { nil }
  }

  private var plan: some View {
    ScrollView {
      VStack(spacing: Space.l) {
        VStack(alignment: .leading, spacing: Space.s) {
          PlanCard(model: model, highlighted: highlighted)
          FloorArea(draft: state.draft)
        }
        .card()
        PlanWarnings(model: model)
        rows(state.placements.filter { !state.isConfirmed($0) }, title: text("Still to measure"))
        rows(state.placements.filter(state.isConfirmed), title: text("Measured"))
        RoomPhotos(room: room, measure: measure)
      }
      .padding(Space.l)
    }
  }

  @ViewBuilder private func rows(_ placements: [MeasurementPlacement], title: String) -> some View {
    if !placements.isEmpty {
      VStack(alignment: .leading, spacing: 0) {
        Text(title)
          .font(.headline)
          .foregroundStyle(.inkSecondary)
          .accessibilityAddTraits(.isHeader)
        ForEach(placements, id: \.self) { placement in
          Button { open(placement) } label: {
            MeasurementRow(
              PlanLabels.text(for: placement, in: state.draft),
              value: state.displayed(placement).map { DimensionValue($0) }
            )
            .contentShape(.rect)
          }
          .buttonStyle(.plain)
          .accessibilityHint(Text("Enter or measure this length", bundle: .module))
          if placement != placements.last { Divider() }
        }
      }
      .card()
    }
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .primaryAction) {
      Button { isEditing = true } label: {
        Label { Text("Edit the plan", bundle: .module) } icon: { Image(systemName: "pencil") }
      }
    }
    ToolbarItemGroup(placement: .secondaryAction) {
      if RoomScan.isSupported {
        Button { asksToReplace = .scan } label: {
          Label { Text("Scan again", bundle: .module) } icon: { Image(systemName: "viewfinder") }
        }
      }
      Button { asksToReplace = .drawing } label: {
        Label { Text("Draw it again", bundle: .module) } icon: { Image(systemName: "square.and.pencil") }
      }
    }
  }

  private func open(_ placement: MeasurementPlacement) {
    measured = model.storedRow(for: placement)
  }
}

private struct PlanCard: View {
  let model: RoomPlanModel
  let highlighted: PlanSelection?
  @State private var size = CGSize.zero
  @ScaledMetric(relativeTo: .footnote) private var textSize = 13.0

  var body: some View {
    RoomPlanDrawing(state: model.state, viewport: viewport, selection: highlighted, textSize: textSize)
      .aspectRatio(ratio, contentMode: .fit)
      .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
      .contentShape(.rect)
      .onTapGesture { location in
        let hit = model.draft.selection(at: viewport.toPlan(Vec2(location)), tolerance: 28 / viewport.scale)
        if case .wall = hit, hit != model.selection { model.selection = hit } else { model.selection = nil }
      }
      .accessibilityElement()
      .accessibilityLabel(Text("Plan of the room, \(model.draft.walls.count) walls", bundle: .module))
  }

  private var viewport: PlanViewport {
    PlanViewport(fitting: model.draft.bounds, in: Vec2(size), padding: PlanArt.margin(textSize: textSize))
  }

  private var ratio: Double {
    let extent = model.draft.bounds.max - model.draft.bounds.min
    return min(max(extent.x / max(extent.y, 1), 0.8), 1.8)
  }
}

private struct FloorArea: View {
  let draft: RoomDraft

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Text("Floor area", bundle: .module)
        .foregroundStyle(.inkSecondary)
      Spacer()
      DimensionText(DimensionValue(
        (draft.area / 1_000_000).formatted(.number.precision(.fractionLength(1))), unit: "m²", isConfirmed: false
      ))
    }
    .accessibilityElement(children: .combine)
  }
}

struct PlanWarnings: View {
  let model: RoomPlanModel

  var body: some View {
    ForEach(conflicts, id: \.self) { conflict in
      Callout(.stop, title: conflict.title, message: conflict.details)
    }
    if model.strongestTurn > 5 * .pi / 180 {
      Callout(
        .note,
        title: text("Some walls turned"),
        message: text("The new length only fits with other angles. Check that the plan still looks like your room.")
      )
    }
  }

  private var conflicts: [Message] {
    let state = model.state
    return state.placements.compactMap { placement in
      state.conflicts[placement].map { error in
        let name = PlanLabels.text(for: placement, in: state.draft)
        return Message(title: text("\(name) does not fit"), details: error.message(in: state.draft).details)
      }
    }
  }
}
