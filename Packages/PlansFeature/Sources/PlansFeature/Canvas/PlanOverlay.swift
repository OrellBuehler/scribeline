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
  let state: StepState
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
            color: isConfirmed ? .action : .inkSecondary,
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
        let tip = viewport.viewPoint(for: pin.point)
        PinMarker(pin: pin) { pinMenu(pin) }
          .position(x: tip.x, y: tip.y - TouchTarget.minimum / 2)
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

  private var text: String {
    "\(distance.value.isConfirmed ? "" : "≈ ")\(distance.value.number) \(distance.value.unit)"
  }

  var body: some View {
    Menu {
      Section(distance.name) { menu() }
    } label: {
      Text(verbatim: text)
        .font(.subheadline.weight(.semibold))
        .monospacedDigit()
        .foregroundStyle(distance.value.isConfirmed ? .ink : .inkSecondary)
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.surface, in: .capsule)
        .frame(minWidth: TouchTarget.minimum, minHeight: TouchTarget.minimum)
        .contentShape(.rect)
    }
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .accessibilityLabel(
      distance.value.isConfirmed
        ? Text(verbatim: "\(distance.name), \(text)")
        : Text("\(distance.name), about \(distance.value.number) \(distance.value.unit), estimated", bundle: .module)
    )
  }
}

private struct PinMarker<MenuContent: View>: View {
  let pin: PlanPinMarker
  @ViewBuilder let menu: () -> MenuContent

  private static var diameter: CGFloat { 32 }
  private static var tip: CGFloat { 10 }

  private var fill: Color {
    switch pin.state {
    case .done: .action
    case .current: .laserText
    case .upcoming, .blocked: .surface
    }
  }

  private var stateName: Text {
    switch pin.state {
    case .done: Text("Done", bundle: .module)
    case .current: Text("Current step", bundle: .module)
    case .upcoming, .blocked: Text("Open", bundle: .module)
    }
  }

  var body: some View {
    Menu {
      Section(pin.title) { menu() }
    } label: {
      VStack(spacing: -3) {
        Circle()
          .fill(fill)
          .overlay {
            if pin.state == .upcoming || pin.state == .blocked {
              Circle().strokeBorder(.inkSecondary, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            }
          }
          .overlay { symbol }
          .frame(width: Self.diameter, height: Self.diameter)
          .zIndex(1)
        PinTip()
          .fill(pin.state == .upcoming || pin.state == .blocked ? .inkSecondary : fill)
          .frame(width: 14, height: Self.tip)
      }
      .frame(width: TouchTarget.minimum, height: TouchTarget.minimum, alignment: .bottom)
      .contentShape(.rect)
    }
    .accessibilityLabel(Text("Step \(pin.number), \(pin.title)", bundle: .module))
    .accessibilityValue(stateName)
  }

  @ViewBuilder private var symbol: some View {
    if pin.state == .done {
      Image(systemName: "checkmark")
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.onAction)
    } else {
      Text(pin.number, format: .number)
        .font(.system(size: 16, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(pin.state == .current ? .onAction : .ink)
    }
  }
}

private struct PinTip: Shape {
  func path(in rect: CGRect) -> Path {
    Path { path in
      path.move(to: CGPoint(x: rect.minX, y: rect.minY))
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
      path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
      path.closeSubpath()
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
