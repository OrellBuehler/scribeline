import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

struct PlanCanvas: View {
  let art: PlanArt

  var body: some View {
    Canvas { context, _ in
      for item in art.items {
        switch item {
        case .fill(let points, let ink):
          context.fill(Path(points, isClosed: true), with: .color(ink.color))
        case .line(let points, let ink, let width, let isDashed):
          context.stroke(
            Path(points, isClosed: false), with: .color(ink.color),
            style: StrokeStyle(lineWidth: width, lineCap: isDashed ? .butt : .round, dash: isDashed ? [4, 4] : [])
          )
        case .dot(let center, let radius, let ink):
          let box = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
          context.fill(Path(ellipseIn: box), with: .color(ink.color))
        case .text(let text, let center, let angle, let size, let ink, let room):
          let label = context.resolve(
            Text(verbatim: text)
              .font(.system(size: size, weight: .semibold))
              .monospacedDigit()
              .foregroundStyle(ink.color)
          )
          guard label.measure(in: CGSize(width: 1000, height: 1000)).width <= room else { continue }
          var turned = context
          turned.translateBy(x: center.x, y: center.y)
          turned.rotate(by: .radians(angle))
          turned.draw(label, at: .zero, anchor: .center)
        }
      }
    }
  }
}

struct RoomPlanDrawing: View {
  let state: RoomPlanState
  let viewport: PlanViewport
  var selection: PlanSelection?
  var showsHandles = false
  var textSize = 13.0

  var body: some View {
    PlanCanvas(art: art)
  }

  private var art: PlanArt {
    var art = PlanArt(state.draft, viewport: viewport, selection: selection)
    art.addDimensions(of: state, textSize: textSize) {
      let value = DimensionValue($0)
      return value.isConfirmed ? value.number : "≈\u{2009}\(value.number)\u{2009}\(value.unit)"
    }
    art.addLetters(size: textSize)
    if showsHandles { art.addHandles() }
    return art
  }
}

public struct PlanThumbnail: View {
  private let draft: RoomDraft?

  public init(_ shape: RoomShape?) {
    draft = shape.flatMap(RoomDraft.init(shape:))
  }

  public var body: some View {
    GeometryReader { geometry in
      if let draft {
        let viewport = PlanViewport(fitting: draft.bounds, in: Vec2(geometry.size), padding: 4)
        PlanCanvas(art: PlanArt(draft, viewport: viewport, thickness: 3))
      }
    }
    .accessibilityHidden(true)
  }
}

extension PlanArt.Ink {
  var color: Color {
    switch self {
    case .floor: .canvas
    case .wall: .action
    case .blank: .surface
    case .text: .ink
    case .secondary: .inkSecondary
    case .estimate: .mark
    case .active: .laser
    case .activeText: .laserText
    }
  }
}

extension Path {
  init(_ points: [Vec2], isClosed: Bool) {
    self.init()
    addLines(points.map { CGPoint($0) })
    if isClosed { closeSubpath() }
  }
}

extension CGPoint {
  init(_ point: Vec2) { self.init(x: point.x, y: point.y) }
}

extension Vec2 {
  init(_ point: CGPoint) { self.init(point.x, point.y) }
  init(_ size: CGSize) { self.init(size.width, size.height) }
}
