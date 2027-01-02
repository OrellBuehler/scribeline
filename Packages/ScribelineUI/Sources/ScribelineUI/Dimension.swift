import SwiftUI

public struct DimensionText: View {
  public enum Size {
    case hero, large, medium, regular

    var points: CGFloat {
      switch self {
      case .hero: 80
      case .large: 34
      case .medium: 28
      case .regular: 22
      }
    }

    var textStyle: Font.TextStyle {
      switch self {
      case .hero, .large: .largeTitle
      case .medium: .title
      case .regular: .title3
      }
    }
  }

  let value: DimensionValue?
  let size: Size
  @ScaledMetric private var points: CGFloat
  @ScaledMetric(relativeTo: .body) private var minimumUnit: CGFloat = 16

  public init(_ value: DimensionValue?, size: Size = .regular) {
    self.value = value
    self.size = size
    _points = ScaledMetric(wrappedValue: size.points, relativeTo: size.textStyle)
  }

  public var body: some View {
    Group {
      if let value {
        let font = Font.system(size: points, weight: .semibold)
        let number = Text(verbatim: value.isConfirmed ? value.number : "≈\u{2009}\(value.number)")
          .font(size == .hero ? font : font.monospacedDigit())
        let gap = Text(verbatim: value.unit.isEmpty ? "" : "\u{2009}")
          .font(.system(size: points))
        let unit = Text(verbatim: value.unit)
          .font(.system(size: max(points * 0.45, minimumUnit), weight: .medium))
          .foregroundStyle(.inkSecondary)
        Text("\(number)\(gap)\(unit)")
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
    .fixedSize(horizontal: false, vertical: true)
  }
}

public struct SourceLabel: View {
  let value: DimensionValue

  public init(_ value: DimensionValue) {
    self.value = value
  }

  public var body: some View {
    content
      .font(.footnote)
      .foregroundStyle(value.isConfirmed ? .ink : .inkSecondary)
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .background {
        let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
        if value.isConfirmed {
          shape.fill(.sunken)
        } else {
          shape.strokeBorder(.mark, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(value.source.map { Text("\(status), \($0)") } ?? status)
  }

  @ViewBuilder private var content: some View {
    if let source = value.source {
      ViewThatFits(in: .horizontal) {
        Text("\(start) · \(source)")
        VStack(alignment: .leading, spacing: 0) {
          start.fixedSize()
          Text(source)
        }
      }
    } else {
      start
    }
  }

  private var status: Text {
    value.isConfirmed ? Text("Confirmed", bundle: .module) : Text("Estimated", bundle: .module)
  }

  private var start: Text {
    let symbol = value.isConfirmed ? Text(Image(systemName: "checkmark")) : Text(verbatim: "≈")
    return Text("\(symbol) \(status)").fontWeight(.semibold)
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
        .stroke(color, style: .scribe(isSolid: isConfirmed))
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
      if let value, value.needsSourceLabel {
        SourceLabel(value)
          .padding(.top, Space.xs)
          .accessibilityHidden(true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .fixedSize(horizontal: false, vertical: true)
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
        DimensionText(value, size: .medium)
          .fixedSize()
      }
      VStack(alignment: .leading, spacing: Space.s) {
        label
        DimensionText(value, size: .medium)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.vertical, Space.s)
    .frame(minHeight: TouchTarget.minimum)
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .combine)
  }

  private var label: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(.body)
        .foregroundStyle(.ink)
      if let value, value.needsSourceLabel {
        SourceLabel(value)
          .accessibilityHidden(true)
      }
    }
  }
}
