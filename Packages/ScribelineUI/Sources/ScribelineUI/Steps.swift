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

public struct StepRow: View {
    let title: String
    let detail: String?
    let state: StepState
    let isFirst: Bool
    let isLast: Bool
    @ScaledMetric(relativeTo: .body) private var markerSize: CGFloat = 26

    public init(_ title: String, detail: String? = nil, state: StepState, isFirst: Bool = false, isLast: Bool = false) {
        self.title = title
        self.detail = detail
        self.state = state
        self.isFirst = isFirst
        self.isLast = isLast
    }

    public var body: some View {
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
        .frame(maxWidth: .infinity, minHeight: markerSize, alignment: .leading)
        .padding(.vertical, Space.m)
        .padding(.leading, markerSize + Space.m)
        .background(alignment: .leading) {
            rail.frame(width: markerSize)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(state.accessibilityText)
    }

    private var rail: some View {
        VStack(spacing: 0) {
            segment(isSolid: state == .done || state == .current)
                .frame(height: Space.m)
                .opacity(isFirst ? 0 : 1)
            marker
                .frame(width: markerSize, height: markerSize)
            segment(isSolid: state == .done)
                .opacity(isLast ? 0 : 1)
        }
    }

    private func segment(isSolid: Bool) -> some View {
        VerticalRule()
            .stroke(isSolid ? Color.action : Color.mark, style: .scribe(isSolid: isSolid))
    }

    @ViewBuilder private var marker: some View {
        switch state {
        case .done:
            Circle()
                .fill(.action)
                .overlay { symbol("checkmark", color: .onAction) }
        case .current:
            Circle()
                .strokeBorder(.laser, lineWidth: 3)
                .overlay {
                    Circle()
                        .fill(.laser)
                        .padding(markerSize * 0.3)
                }
        case .upcoming:
            Circle()
                .strokeBorder(.mark, lineWidth: 2)
        case .blocked:
            Circle()
                .strokeBorder(.mark, lineWidth: 2)
                .overlay { symbol("lock.fill", color: .inkSecondary) }
        }
    }

    private func symbol(_ name: String, color: Color) -> some View {
        Image(systemName: name)
            .font(.system(size: markerSize * 0.44, weight: .bold))
            .foregroundStyle(color)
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
            if fraction < 1 {
                Tick(position: fraction)
                    .stroke(.laser, style: .scribe(isSolid: true, lineWidth: 3))
            }
        }
        .frame(height: 14)
        .accessibilityElement()
        .accessibilityLabel(Text("\(completed) of \(total) steps done", bundle: .module))
    }
}
