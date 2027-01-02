import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

struct PlanCanvas: View {
  let art: PlanArt

  var body: some View {
    Canvas { context, _ in
      var taken: [CGRect] = []
      for item in art.items {
        context.draw(item)
        if case .text(let label) = item { taken.append(context.measure(label).box) }
      }
      let dimensions = art.dimensions.map { (dimension: $0, label: context.measure($0.label)) }
      let fitting = dimensions.filter { $0.label.width <= $0.dimension.room }
      let tight = dimensions.filter { $0.dimension.room < $0.label.width && $0.label.width <= $0.dimension.mostRoom }
      var withoutNumber = dimensions.filter { $0.dimension.mostRoom < $0.label.width }.map(\.dimension)
      for (dimension, label) in fitting + tight {
        guard label.width <= dimension.room || !taken.contains(where: label.box.intersects) else {
          withoutNumber.append(dimension)
          continue
        }
        for line in dimension.lines { context.draw(line) }
        context.draw(.text(dimension.label))
        taken.append(label.box)
      }
      for dimension in withoutNumber where !dimension.lines.contains(where: { $0.touches(taken) }) {
        for line in dimension.lines { context.draw(line) }
      }
    }
  }
}

extension PlanArt.Item {
  fileprivate func touches(_ boxes: [CGRect]) -> Bool {
    guard case .line(let points, _, _, _) = self else { return false }
    let box = Path(points, isClosed: false).boundingRect.insetBy(dx: -1, dy: -1)
    return boxes.contains(where: box.intersects)
  }
}

extension GraphicsContext {
  fileprivate func draw(_ item: PlanArt.Item) {
    switch item {
    case .fill(let points, let ink):
      fill(Path(points, isClosed: true), with: .color(ink.color))
    case .line(let points, let ink, let width, let isDashed):
      stroke(
        Path(points, isClosed: false), with: .color(ink.color),
        style: StrokeStyle(lineWidth: width, lineCap: isDashed ? .butt : .round, dash: isDashed ? [4, 4] : [])
      )
    case .dot(let center, let radius, let ink):
      let box = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
      fill(Path(ellipseIn: box), with: .color(ink.color))
    case .text(let label):
      var turned = self
      turned.translateBy(x: label.center.x, y: label.center.y)
      turned.rotate(by: .radians(label.angle))
      turned.draw(resolve(label), at: .zero, anchor: .center)
    }
  }

  private func resolve(_ label: PlanArt.Label) -> ResolvedText {
    resolve(
      Text(verbatim: label.text)
        .font(.system(size: label.size, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(label.ink.color)
    )
  }

  fileprivate func measure(_ label: PlanArt.Label) -> (width: Double, box: CGRect) {
    let size = resolve(label).measure(in: CGSize(width: 1000, height: 1000))
    let place = CGAffineTransform(translationX: label.center.x, y: label.center.y).rotated(by: label.angle)
    return (size.width, CGRect(origin: CGPoint(x: -size.width / 2, y: -size.height / 2), size: size).applying(place))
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
