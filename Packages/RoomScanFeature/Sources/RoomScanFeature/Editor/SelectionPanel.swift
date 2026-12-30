import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

struct SelectionPanel: View {
  let model: RoomPlanModel
  let measure: (MeasuredLength) -> Void

  private var draft: RoomDraft { model.draft }

  var body: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      switch model.selection {
      case .wall(let id): wall(id)
      case .opening(let id): opening(id)
      case .corner(let id): corner(id)
      case nil:
        Text("Tap a wall, corner, door or window. Then drag it, measure it or change it.", bundle: .module)
          .font(.subheadline)
          .foregroundStyle(.inkSecondary)
      }
    }
    .padding(Space.l)
    .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
    .background(.canvas)
  }

  @ViewBuilder private func wall(_ id: UUID) -> some View {
    title(PlanLabels.wall(id, in: draft))
    if let index = draft.index(of: id) {
      let usesCeiling = model.state.usesCeilingHeight(draft.walls[index])
      values([(text("Length"), .wallLength(id))] + (usesCeiling
        ? [(text("Height"), .ceilingHeight)]
        : [(text("Height on the left"), .wallStartHeight(id)), (text("Height on the right"), .wallEndHeight(id))]))
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Space.s) { wallActions(id, usesCeiling: usesCeiling) }
        ScrollView(.horizontal) { HStack(spacing: Space.s) { wallActions(id, usesCeiling: usesCeiling) } }
          .contentMargins(.horizontal, Space.l, for: .scrollContent)
          .padding(.horizontal, -Space.l)
      }
      if !draft.canMove(wall: index) {
        hint(text("This wall stays where it is, because the length of a wall next to it is confirmed."))
      }
    }
  }

  @ViewBuilder private func wallActions(_ id: UUID, usesCeiling: Bool) -> some View {
    action(text("Door"), "door.left.hand.closed") { model.add(.door, to: id) }
    action(text("Window"), "window.vertical.closed") { model.add(.window, to: id) }
    action(text("Passage"), "rectangle.portrait") { model.add(.passage, to: id) }
    action(text("Corner"), "point.topleft.down.to.point.bottomright.curvepath") { model.splitWall(id) }
    if usesCeiling {
      action(text("Own height"), "arrow.up.and.down") { open(.wallStartHeight(id)) }
    }
  }

  @ViewBuilder private func opening(_ id: UUID) -> some View {
    title(PlanLabels.opening(id, in: draft))
    values([
      (text("Width"), .openingWidth(id)), (text("Height"), .openingHeight(id)),
      (text("From the left corner"), .openingOffset(id)), (text("Above the floor"), .openingSillHeight(id)),
    ])
    action(text("Delete"), "trash") { model.deleteSelection() }
  }

  @ViewBuilder private func corner(_ id: UUID) -> some View {
    title(draft.cornerName(id))
    if let index = draft.index(of: id) {
      let degrees = draft.innerAngle(at: index) * 180 / .pi
      Text("About \(degrees.formatted(.number.precision(.fractionLength(0))))°", bundle: .module)
        .font(.title3.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(.ink)
      action(text("Delete"), "trash") { model.deleteSelection() }
      if !draft.canMove(corner: index) {
        hint(text("This corner stays where it is, because both walls are confirmed."))
      }
    }
  }

  private func open(_ placement: MeasurementPlacement) {
    if let row = model.storedRow(for: placement) { measure(row) }
  }

  private func title(_ name: String) -> some View {
    Text(name)
      .font(.headline)
      .foregroundStyle(.laserText)
      .accessibilityAddTraits(.isHeader)
  }

  private func hint(_ message: String) -> some View {
    Text(message)
      .font(.footnote)
      .foregroundStyle(.inkSecondary)
  }

  @ViewBuilder private func values(_ items: [(name: String, placement: MeasurementPlacement)]) -> some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: Space.s)], spacing: Space.s) {
      ForEach(items, id: \.placement) { item in
        Button { open(item.placement) } label: {
          VStack(alignment: .leading, spacing: 2) {
            Text(item.name)
              .font(.footnote)
              .foregroundStyle(.inkSecondary)
            DimensionText(model.state.displayed(item.placement).map { DimensionValue($0) })
          }
          .card(padding: Space.m)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Enter or measure this length", bundle: .module))
      }
    }
    if !items.allSatisfy({ model.state.isConfirmed($0.placement) }) {
      hint(text("Values with ≈ are estimated. Tap to measure."))
    }
  }

  private func action(_ name: String, _ symbol: String, _ perform: @escaping @MainActor () -> Void) -> some View {
    Button(action: perform) {
      Label { Text(name) } icon: { Image(systemName: symbol) }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.ink)
        .padding(.horizontal, Space.m)
        .frame(minHeight: TouchTarget.minimum)
        .background(.sunken, in: .capsule)
    }
    .buttonStyle(.plain)
  }
}
