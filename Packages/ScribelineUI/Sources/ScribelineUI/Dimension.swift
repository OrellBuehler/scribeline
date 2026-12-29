import SwiftUI

public struct DimensionValue: Equatable, Sendable {
    public var number: String
    public var unit: String
    public var source: String
    public var isConfirmed: Bool

    public init(_ number: String, unit: String, source: String, isConfirmed: Bool) {
        self.number = number
        self.unit = unit
        self.source = source
        self.isConfirmed = isConfirmed
    }

    var accessibilityText: Text {
        isConfirmed
            ? Text("\(number) \(unit), confirmed, \(source)", bundle: .module)
            : Text("about \(number) \(unit), estimated, \(source)", bundle: .module)
    }
}

public struct DimensionText: View {
    public enum Size {
        case hero, large, regular

        var points: CGFloat {
            switch self {
            case .hero: 64
            case .large: 34
            case .regular: 20
            }
        }

        var textStyle: Font.TextStyle {
            switch self {
            case .hero, .large: .largeTitle
            case .regular: .title3
            }
        }
    }

    let value: DimensionValue?
    @ScaledMetric private var points: CGFloat

    public init(_ value: DimensionValue?, size: Size = .regular) {
        self.value = value
        _points = ScaledMetric(wrappedValue: size.points, relativeTo: size.textStyle)
    }

    public var body: some View {
        Group {
            if let value {
                let number = Text(verbatim: value.isConfirmed ? value.number : "≈\u{2009}\(value.number)")
                    .font(.system(size: points, weight: .semibold))
                    .monospacedDigit()
                let unit = Text(verbatim: value.unit)
                    .font(.system(size: max(points * 0.45, 13), weight: .medium))
                    .foregroundStyle(.inkSecondary)
                Text("\(number)\u{2009}\(unit)")
                    .accessibilityLabel(value.accessibilityText)
            } else {
                Text(verbatim: "–")
                    .font(.system(size: points, weight: .semibold))
                    .foregroundStyle(.mark)
                    .accessibilityLabel(Text("Not measured yet", bundle: .module))
            }
        }
        .foregroundStyle(.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.4)
    }
}

public struct SourceLabel: View {
    let value: DimensionValue

    public init(_ value: DimensionValue) {
        self.value = value
    }

    public var body: some View {
        HStack(spacing: Space.xs) {
            if value.isConfirmed {
                Image(systemName: "checkmark")
                    .imageScale(.small)
                Text("Confirmed", bundle: .module)
            } else {
                Text(verbatim: "≈")
                Text("Estimated", bundle: .module)
            }
            Text(verbatim: "· \(value.source)")
                .fontWeight(.regular)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(value.isConfirmed ? .ink : .inkSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background {
            if value.isConfirmed {
                Capsule().fill(.sunken)
            } else {
                Capsule().strokeBorder(.mark, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

public struct DimensionLine: View {
    let isConfirmed: Bool
    let isActive: Bool

    public init(isConfirmed: Bool, isActive: Bool = false) {
        self.isConfirmed = isConfirmed
        self.isActive = isActive
    }

    public var body: some View {
        let color: Color = isActive ? .laser : isConfirmed ? .action : .mark
        ZStack {
            Rule()
                .stroke(color, style: .scribe(isSolid: isConfirmed || isActive))
            Tick(position: 0)
                .stroke(color, style: .scribe(isSolid: true))
            Tick(position: 1)
                .stroke(color, style: .scribe(isSolid: true))
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

public struct DimensionHero: View {
    let title: String
    let value: DimensionValue?
    let isActive: Bool

    public init(_ title: String, value: DimensionValue?, isActive: Bool = false) {
        self.title = title
        self.value = value
        self.isActive = isActive
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.inkSecondary)
            DimensionText(value, size: .hero)
            DimensionLine(isConfirmed: value?.isConfirmed ?? false, isActive: isActive)
            if let value {
                SourceLabel(value)
                    .padding(.top, Space.xs)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

public struct MeasurementRow: View {
    let title: String
    let value: DimensionValue?

    public init(_ title: String, value: DimensionValue?) {
        self.title = title
        self.value = value
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.l) {
                label
                Spacer(minLength: 0)
                DimensionText(value, size: .regular)
                    .fixedSize()
            }
            VStack(alignment: .leading, spacing: Space.s) {
                label
                DimensionText(value, size: .regular)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Space.s)
        .frame(minHeight: TouchTarget.minimum)
        .accessibilityElement(children: .combine)
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.body)
                .foregroundStyle(.ink)
            if let value {
                SourceLabel(value)
                    .accessibilityHidden(true)
            }
        }
    }
}
