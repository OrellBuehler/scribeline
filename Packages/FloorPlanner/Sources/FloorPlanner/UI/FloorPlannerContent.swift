#if os(iOS)
import ScribelineCore
import ScribelineUI
import SwiftUI

struct FloorPlannerContent: View {
  @Bindable var model: FloorPlannerModel
  let onEditRoom: () -> Void
  @ScaledMetric var iconWidth: CGFloat = 26
  @Environment(\.dynamicTypeSize) private var typeSize

  private var isConfirmed: Bool { model.status == .confirmed }

  var body: some View {
    if model.room?.shape == nil {
      ContentUnavailableView {
        Label {
          Text("This room has no outline yet", bundle: .module)
        } icon: {
          Image(systemName: "square.dashed")
        }
      } description: {
        Text("Draw or scan the room first. The planner works from its walls.", bundle: .module)
      }
      .background(.canvas)
      .mainActionBar {
        Button(action: onEditRoom) { Text("Draw the room", bundle: .module) }
      }
    } else {
      ScrollView {
        VStack(spacing: Space.l) {
          Picker(selection: $model.draft.direction) {
            ForEach(LayingDirection.allCases, id: \.self) { direction in
              Text(direction.title).tag(direction)
            }
          } label: {
            Text("Laying direction", bundle: .module)
          }
          .pickerStyle(.segmented)
          .controlSize(.large)
          cards
        }
        .padding(Space.l)
      }
      .background(.canvas)
      .mainActionBar { mainAction }
    }
  }

  var cards: some View {
    VStack(spacing: Space.l) {
      if let plan = model.plan {
        layout(plan)
        purchase(plan)
      } else if case .failure(let error) = model.result {
        Callout(.note, title: error.title, message: error.message)
      } else {
        Callout(
          .note,
          title: String(localized: "Which planks do you want to lay?", bundle: .module),
          message: String(localized: "Their size is printed on the pack.", bundle: .module)
        )
      }
      links
      if let plan = model.plan {
        notes(plan)
      }
    }
  }

  private func layout(_ plan: FloorPlan) -> some View {
    VStack(alignment: .leading, spacing: Space.m) {
      LayoutDrawing(plan: plan, isConfirmed: isConfirmed)
      if plan.direction != .diagonal, let first = plan.rows.first, let last = plan.rows.last, last.isRipped {
        LabeledContent {
          DimensionText(
            DimensionValue(
              last.width.rounded().formatted(.number.grouping(.never)), unit: "mm", isConfirmed: isConfirmed),
            size: .large
          )
        } label: {
          HStack(spacing: Space.s) {
            Rectangle()
              .fill(.hairline)
              .border(.action, width: 2)
              .frame(width: 18, height: 10)
              .accessibilityHidden(true)
            if first.isRipped {
              Text("First and last row", bundle: .module)
            } else {
              Text("Last row", bundle: .module)
            }
          }
          .font(.headline)
          .foregroundStyle(.ink)
        }
      }
    }
    .card()
  }

  private func purchase(_ plan: FloorPlan) -> some View {
    VStack(alignment: .leading, spacing: Space.l) {
      DimensionHero(
        String(localized: "To buy", bundle: .module),
        value: DimensionValue(
          plan.packs.formatted(),
          unit: packUnit(plan.packs),
          source: isConfirmed
            ? String(localized: "Walls measured", bundle: .module)
            : String(localized: "Walls not measured", bundle: .module),
          isConfirmed: isConfirmed
        )
      )
      VStack(spacing: Space.s) {
        figure(
          Text("Floor area", bundle: .module),
          plan.floorAreaInSquareMeters.formatted(.number.precision(.fractionLength(1))), unit: "m²"
        )
        figure(
          Text("Cutting waste", bundle: .module),
          (plan.cuttingWaste * 100).formatted(.number.precision(.fractionLength(0))), unit: "%"
        )
        figure(Text("Planks to lay", bundle: .module), plan.boardsToLay.formatted())
        figure(Text("Planks left over", bundle: .module), plan.boardsLeftOver.formatted())
      }
      if let comparison {
        Text(verbatim: comparison)
          .font(.footnote.monospacedDigit())
          .foregroundStyle(.inkSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .card()
  }

  private var comparison: String? {
    guard let plans = try? model.result?.get() else { return nil }
    return LayingDirection.allCases
      .filter { $0 != model.draft.direction }
      .map { direction in
        let packs = plans[direction].packs
        return "\(direction.title): \(isConfirmed ? "" : "≈\u{2009}")\(packs.formatted())\u{00A0}\(packUnit(packs))"
      }
      .joined(separator: " · ")
  }

  private var links: some View {
    VStack(spacing: 0) {
      NavigationLink {
        PlankView(draft: $model.draft)
      } label: {
        link(Text("Planks", bundle: .module), systemImage: "rectangle.split.3x3", detail: plankSize)
      }
      if isConfirmed, let plan = model.plan {
        Divider()
        NavigationLink {
          CutListView(plan: plan)
        } label: {
          link(
            Text("Cut list", bundle: .module),
            systemImage: "scissors",
            detail: String(localized: "\(plan.rows.count) rows", bundle: .module)
          )
        }
      }
    }
    .buttonStyle(.plain)
    .card(padding: 0)
  }

  private var plankSize: String {
    guard let covering = model.input?.covering else { return String(localized: "Enter size", bundle: .module) }
    let length = covering.boardLength.millimeters.formatted(.number.grouping(.never))
    return "\(length) × \(covering.boardWidth.formatted())"
  }

  private var linkLayout: AnyLayout {
    typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs)) : AnyLayout(HStackLayout(spacing: Space.m))
  }

  private func link(_ title: Text, systemImage: String, detail: String) -> some View {
    HStack(spacing: Space.m) {
      Image(systemName: systemImage)
        .foregroundStyle(.inkSecondary)
        .frame(width: iconWidth)
        .accessibilityHidden(true)
      linkLayout {
        title
          .foregroundStyle(.ink)
          .frame(maxWidth: .infinity, alignment: .leading)
        Text(verbatim: detail)
          .monospacedDigit()
          .foregroundStyle(.inkSecondary)
          .layoutPriority(1)
      }
      Image(systemName: "chevron.right")
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.mark)
        .accessibilityHidden(true)
    }
    .padding(.horizontal, Space.l)
    .padding(.vertical, Space.s)
    .frame(minHeight: TouchTarget.main)
    .contentShape(.rect)
  }

  @ViewBuilder private func notes(_ plan: FloorPlan) -> some View {
    if !isConfirmed {
      Callout(
        .note,
        title: String(localized: "This is an estimate", bundle: .module),
        message: String(
          localized: "Measure the walls with a tape or laser before you buy. The cut list appears after that.",
          bundle: .module
        )
      )
    }
    if !plan.rowsBreakingRules.isEmpty {
      let rows = plan.rowsBreakingRules.map { $0.formatted() }.formatted(.list(type: .and))
      Callout(
        .note,
        title: String(localized: "Some laying rules are not kept", bundle: .module),
        message: String(
          localized: "Check joints, short pieces and narrow strips in these rows: \(rows)", bundle: .module)
      )
    }
    if let purchase = model.purchase, purchase.isPurchased, Double(plan.packs) > purchase.quantity {
      Callout(
        .note,
        title: String(localized: "You need more packs", bundle: .module),
        message: String(
          localized: "You bought \(purchase.quantity.formatted()), and this layout needs \(plan.packs.formatted()).",
          bundle: .module
        )
      )
    }
    if plan.mayNeedExpansionJoint {
      Callout(
        .note,
        title: String(localized: "Longer than 8 m", bundle: .module),
        message: String(
          localized: "Many click floors need an expansion joint at this size. Check the instructions in the pack.",
          bundle: .module
        )
      )
    }
  }

  @ViewBuilder private var mainAction: some View {
    if let plan = model.plan {
      if isConfirmed {
        shoppingListButton(plan)
      } else {
        Button(action: onEditRoom) { Text("Measure the walls", bundle: .module) }
      }
    } else if case .failure(let error) = model.result, error.isAboutTheRoom {
      Button(action: onEditRoom) { Text("Correct the room", bundle: .module) }
    } else {
      NavigationLink {
        PlankView(draft: $model.draft)
      } label: {
        Text("Enter plank size", bundle: .module)
      }
    }
  }

  private func shoppingListButton(_ plan: FloorPlan) -> some View {
    let listed = model.purchase
    let isBought = listed?.isPurchased ?? false
    let isUpToDate = listed?.quantity == Double(plan.packs)
    return Button {
      model.addToShoppingList(
        name: plan.covering.name.isEmpty ? String(localized: "Floor planks", bundle: .module) : plan.covering.name,
        unit: "packs"
      )
    } label: {
      if isBought {
        Label(String(localized: "Bought", bundle: .module), systemImage: "checkmark")
      } else if isUpToDate {
        Label(String(localized: "On the shopping list", bundle: .module), systemImage: "checkmark")
      } else if listed == nil {
        Text("Add to shopping list", bundle: .module)
      } else {
        Text("Update shopping list", bundle: .module)
      }
    }
    .disabled(isBought || isUpToDate)
  }

  private func figure(_ label: Text, _ number: String, unit: String = "") -> some View {
    LabeledContent {
      DimensionText(DimensionValue(number, unit: unit, isConfirmed: isConfirmed))
    } label: {
      label.foregroundStyle(.inkSecondary)
    }
  }

  private func packUnit(_ count: Int) -> String {
    count == 1 ? String(localized: "pack", bundle: .module) : String(localized: "packs", bundle: .module)
  }
}

extension LayingDirection {
  fileprivate var title: String {
    switch self {
    case .lengthwise: String(localized: "Lengthwise", bundle: .module)
    case .crosswise: String(localized: "Crosswise", bundle: .module)
    case .diagonal: String(localized: "Diagonal", bundle: .module)
    }
  }
}

extension FloorPlanError {
  fileprivate var isAboutTheRoom: Bool { self == .invalidOutline || self == .tooNarrow }

  fileprivate var title: String {
    switch self {
    case .invalidOutline: String(localized: "The room outline is not closed", bundle: .module)
    case .tooNarrow: String(localized: "The room is too narrow", bundle: .module)
    case .invalidCovering, .tooManyBoards: String(localized: "Check the plank size", bundle: .module)
    }
  }

  fileprivate var message: String {
    switch self {
    case .invalidOutline:
      String(localized: "Two walls cross each other. Correct the room and try again.", bundle: .module)
    case .tooNarrow:
      String(localized: "Part of the room is narrower than the gaps to its walls.", bundle: .module)
    case .invalidCovering, .tooManyBoards:
      String(localized: "Length and width are in millimetres, as printed on the pack.", bundle: .module)
    }
  }
}
#endif
