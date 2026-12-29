import PlanData
import ScribelineStore
import ScribelineUI
import SwiftUI

struct PlanDistance: Identifiable, Equatable {
  let id: UUID
  let name: String
  let line: PlanLine
  let value: DimensionValue
}

struct PlanPinMarker: Identifiable, Equatable {
  let id: UUID
  let stepID: UUID
  let point: PagePoint
  let title: String
  let number: Int
  let isDone: Bool
}

struct PlanOverlay<DistanceMenu: View, PinMenu: View>: View {
  let camera: PlanCamera
  let distances: [PlanDistance]
  let pins: [PlanPinMarker]
  let references: [PlanLine]
  let draft: LineDraft?
  let showsCrosshair: Bool
  let isInteractive: Bool
  @ViewBuilder let distanceMenu: (PlanDistance) -> DistanceMenu
  @ViewBuilder let pinMenu: (PlanPinMarker) -> PinMenu

  var body: some View {
    let viewport = camera.viewport
    ZStack {
      Canvas { context, _ in
        for distance in distances {
          let isConfirmed = distance.value.isConfirmed
          context.strokeDimension(
            distance.line,
            in: viewport,
            color: isConfirmed ? .action : .mark,
            isDashed: !isConfirmed
          )
        }
        for line in references {
          context.strokeDimension(line, in: viewport, color: .action, isDashed: false)
        }
        if let line = draft?.preview(to: camera.center) {
          context.strokeDimension(line, in: viewport, color: .laser, isDashed: true)
        }
      }
      .allowsHitTesting(false)
      .accessibilityHidden(true)

      ForEach(distances) { distance in
        if distance.line.length * viewport.zoom > 56 {
          DistanceLabel(distance: distance) { distanceMenu(distance) }
            .position(viewport.viewPoint(for: distance.line.midpoint))
        }
      }
      ForEach(pins) { pin in
        PinMarker(pin: pin) { pinMenu(pin) }
          .position(viewport.viewPoint(for: pin.point))
      }
      if showsCrosshair {
        Crosshair()
      }
    }
    .allowsHitTesting(isInteractive)
    .environment(\.colorScheme, .light)
  }
}

struct Crosshair: View {
  var body: some View {
    Path { path in
      path.move(to: CGPoint(x: 0, y: 24))
      path.addLine(to: CGPoint(x: 20, y: 24))
      path.move(to: CGPoint(x: 28, y: 24))
      path.addLine(to: CGPoint(x: 48, y: 24))
      path.move(to: CGPoint(x: 24, y: 0))
      path.addLine(to: CGPoint(x: 24, y: 20))
      path.move(to: CGPoint(x: 24, y: 28))
      path.addLine(to: CGPoint(x: 24, y: 48))
      path.addEllipse(in: CGRect(x: 23, y: 23, width: 2, height: 2))
    }
    .stroke(.laser, lineWidth: 1.5)
    .frame(width: 48, height: 48)
    .shadow(color: .white, radius: 1)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

private struct DistanceLabel<MenuContent: View>: View {
  let distance: PlanDistance
  @ViewBuilder let menu: () -> MenuContent

  private var spokenValue: String {
    "\(distance.value.isConfirmed ? "" : "≈ ")\(distance.value.number) \(distance.value.unit)"
  }

  var body: some View {
    Menu {
      Section(distance.name) { menu() }
    } label: {
      DimensionText(distance.value, size: .regular)
        .fixedSize()
        .scaleEffect(0.8)
        .padding(.horizontal, Space.xs)
        .background(.surface.opacity(0.92), in: .capsule)
        .frame(minWidth: TouchTarget.minimum, minHeight: TouchTarget.minimum)
        .contentShape(.rect)
    }
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .accessibilityLabel(Text(verbatim: "\(distance.name), \(spokenValue)"))
  }
}

private struct PinMarker<MenuContent: View>: View {
  let pin: PlanPinMarker
  @ViewBuilder let menu: () -> MenuContent

  private static var diameter: CGFloat { 32 }
  private static var stem: CGFloat { 12 }

  var body: some View {
    Menu {
      Section(pin.title) { menu() }
    } label: {
      VStack(spacing: 0) {
        Circle()
          .fill(pin.isDone ? .action : .surface)
          .strokeBorder(.action, lineWidth: 2)
          .overlay { symbol }
          .frame(width: Self.diameter, height: Self.diameter)
        Rectangle()
          .fill(.action)
          .frame(width: 2, height: Self.stem)
      }
      .frame(minWidth: TouchTarget.minimum)
      .contentShape(.rect)
    }
    .offset(y: -(Self.diameter + Self.stem) / 2)
    .accessibilityLabel(Text("Step \(pin.number), \(pin.title)", bundle: .module))
    .accessibilityValue(pin.isDone ? Text("Done", bundle: .module) : Text("Open", bundle: .module))
  }

  @ViewBuilder private var symbol: some View {
    if pin.isDone {
      Image(systemName: "checkmark")
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.onAction)
    } else {
      Text(pin.number, format: .number)
        .font(.system(size: 15, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(.ink)
    }
  }
}

extension GraphicsContext {
  fileprivate func strokeDimension(_ line: PlanLine, in viewport: PlanViewport, color: Color, isDashed: Bool) {
    let start = viewport.viewPoint(for: line.start)
    let end = viewport.viewPoint(for: line.end)
    let length = hypot(end.x - start.x, end.y - start.y)
    guard length > 0 else { return }
    let path = Path { path in
      path.move(to: start)
      path.addLine(to: end)
    }
    let ticks = Path { path in
      let x = (end.x - start.x) / length
      let y = (end.y - start.y) / length
      let tick = CGVector(dx: (x - y) * 6, dy: (y + x) * 6)
      for point in [start, end] {
        path.move(to: CGPoint(x: point.x - tick.dx, y: point.y - tick.dy))
        path.addLine(to: CGPoint(x: point.x + tick.dx, y: point.y + tick.dy))
      }
    }
    stroke(path, with: .color(.white.opacity(0.8)), lineWidth: 5)
    stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2, dash: isDashed ? [5, 4] : []))
    stroke(ticks, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round))
  }
}
