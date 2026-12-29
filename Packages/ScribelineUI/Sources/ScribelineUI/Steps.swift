import SwiftUI

public enum StepState: Sendable {
  case done, current, upcoming, blocked

  var accessibilityText: Text {
    switch self {
    case .done: Text("Done", bundle: .module)
    case .current: Text("Current step", bundle: .module)
    case .upcoming: Text("Not started", bundle: .module)
    case .blocked: Text("Waits for another step", bundle: .module)
    }
  }
}

public struct StepMarker: View {
  static let inset: CGFloat = 2

  let state: StepState
  @ScaledMetric(relativeTo: .body) private var lineHeight: CGFloat = 22

  public init(_ state: StepState) {
    self.state = state
  }

  public var body: some View {
    let size = lineHeight + 2 * Self.inset
    Group {
      switch state {
      case .done:
        Circle()
          .fill(.action)
          .overlay { symbol("checkmark", size: size, color: .onAction) }
      case .current:
        Circle()
          .strokeBorder(.laser, lineWidth: 3)
          .overlay {
            Circle()
              .fill(.laser)
              .padding(size * 0.3)
          }
      case .upcoming:
        openCircle
      case .blocked:
        openCircle
          .overlay { symbol("lock.fill", size: size, color: .inkSecondary) }
      }
    }
    .frame(width: size, height: size)
    .accessibilityElement()
    .accessibilityLabel(state.accessibilityText)
  }

  private var openCircle: some View {
    Circle()
      .strokeBorder(.mark, style: .scribe(isSolid: false))
  }

  private func symbol(_ name: String, size: CGFloat, color: Color) -> some View {
    Image(systemName: name)
      .font(.system(size: size * 0.44, weight: .bold))
      .foregroundStyle(color)
  }
}

public struct StepRow: View {
  let title: String
  let detail: String?
  let value: DimensionValue?
  let state: StepState
  let isFirst: Bool
  let isLast: Bool
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .body) private var lineHeight: CGFloat = 22

  public init(
    _ title: String,
    detail: String? = nil,
    value: DimensionValue? = nil,
    state: StepState,
    isFirst: Bool = false,
    isLast: Bool = false
  ) {
    self.title = title
    self.detail = detail
    self.value = value
    self.state = state
    self.isFirst = isFirst
    self.isLast = isLast
  }

  public var body: some View {
    layout {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(state == .current ? .body.weight(.semibold) : .body)
          .foregroundStyle(state == .done ? .inkSecondary : .ink)
        if let detail {
          Text(detail)
            .font(.subheadline)
            .foregroundStyle(.inkSecondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if let value {
        DimensionText(value)
          .layoutPriority(1)
      }
    }
    .padding(.vertical, Space.m + StepMarker.inset)
    .padding(.leading, lineHeight + 2 * StepMarker.inset + Space.m)
    .fixedSize(horizontal: false, vertical: true)
    .background(alignment: .leading) {
      rail.accessibilityHidden(true)
    }
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
    .accessibilityValue(state.accessibilityText)
  }

  private var layout: AnyLayout {
    dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs))
      : AnyLayout(HStackLayout(alignment: .top, spacing: Space.m))
  }

  private var rail: some View {
    VStack(spacing: 0) {
      segment(isSolid: state == .done || state == .current)
        .frame(height: Space.m)
        .opacity(isFirst ? 0 : 1)
      StepMarker(state)
      segment(isSolid: state == .done)
        .opacity(isLast ? 0 : 1)
    }
    .fixedSize(horizontal: true, vertical: false)
  }

  private func segment(isSolid: Bool) -> some View {
    VerticalRule()
      .stroke(isSolid ? Color.action : Color.mark, style: .scribe(isSolid: isSolid))
      .frame(width: 2)
  }
}

public struct ProgressLine: View {
  let completed: Int
  let total: Int

  public init(completed: Int, total: Int) {
    self.completed = completed
    self.total = total
  }

  private var fraction: CGFloat {
    total > 0 ? min(max(CGFloat(completed) / CGFloat(total), 0), 1) : 0
  }

  public var body: some View {
    ZStack {
      Rule(start: fraction, end: 1)
        .stroke(.mark, style: .scribe(isSolid: false))
      Rule(start: 0, end: fraction)
        .stroke(.action, style: .scribe(isSolid: true, lineWidth: 3))
      if fraction > 0, fraction < 1 {
        Tick(position: fraction)
          .stroke(.laser, style: .scribe(isSolid: true, lineWidth: 3))
      }
    }
    .frame(height: 14)
    .accessibilityElement()
    .accessibilityLabel(Text("\(completed) of \(total) steps done", bundle: .module))
  }
}
