import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

struct PhotoCanvas: View {
  let image: UIImage
  let rows: [MeasuredLength]
  let value: DimensionValue?
  @Binding var marking: PhotoMarking?

  @State private var viewport: PlanViewport?
  @State private var size = CGSize.zero
  @State private var drag: Drag?
  @State private var pinchStart: PlanViewport?
  @GestureState private var isDragging = false
  @GestureState private var isPinching = false
  @ScaledMetric(relativeTo: .footnote) private var textSize = 14.0

  private enum Drag {
    case moving(Int, by: Vec2)
    case panning(from: PlanViewport, at: Vec2)
    case ignored
  }

  private func whole(in size: CGSize) -> PlanViewport {
    PlanViewport(fitting: (min: .zero, max: Vec2(image.size)), in: Vec2(size), padding: 0)
  }

  private func zoomLimits(in size: CGSize) -> ClosedRange<Double> {
    let scale = whole(in: size).scale
    return scale...(scale * 12)
  }

  private func shown(in size: CGSize) -> PlanViewport {
    guard let viewport else { return whole(in: size) }
    return viewport
      .zoomed(by: 1, around: Vec2(size) / 2, limits: zoomLimits(in: size))
      .filled(with: Vec2(image.size), in: Vec2(size))
  }

  var body: some View {
    Canvas { context, size in
      let shown = shown(in: size)
      let picture = context.resolve(Image(uiImage: image))
      context.draw(picture, in: frame(shown))
      for row in rows {
        if let line = PhotoLine(row) {
          draw(line, DimensionValue(row), color: .white, shown: shown, in: context)
        }
      }
      guard let marking else { return }
      if let line = marking.line { draw(line, value, color: .laser, shown: shown, in: context) }
      for end in marking.ends { drawEnd(at: shown.toScreen(end), in: context) }
      if case .moving(let end, _) = drag, marking.ends.indices.contains(end) {
        drawLoupe(picture, over: marking.ends[end], shown: shown, size: size, in: context)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.black)
    .clipped()
    .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
    .contentShape(.rect)
    .onTapGesture { marking?.place(shown(in: size).toPlan(Vec2($0))) }
    .gesture(dragging.simultaneously(with: pinching))
    .onChange(of: isDragging) { if !isDragging { drag = nil } }
    .onChange(of: isPinching) { if !isPinching { pinchStart = nil } }
    .accessibilityElement()
    .accessibilityLabel(Text("Photo with \(rows.count) lengths", bundle: .module))
    .accessibilityDirectTouch(marking != nil, options: .requiresActivation)
  }

  private var dragging: some Gesture {
    DragGesture(minimumDistance: 2)
      .updating($isDragging) { _, isDragging, _ in isDragging = true }
      .onChanged { value in
        if isPinching { drag = .ignored }
        let point = Vec2(value.location)
        let start = drag ?? begin(at: Vec2(value.startLocation))
        drag = start
        switch start {
        case .moving(let end, let offset): marking?.move(end, to: shown(in: size).toPlan(point) + offset)
        case .panning(let origin, let from): viewport = origin.panned(by: point - from)
        case .ignored: break
        }
      }
  }

  private var pinching: some Gesture {
    MagnifyGesture()
      .updating($isPinching) { _, isPinching, _ in isPinching = true }
      .onChanged { value in
        if drag != nil { drag = .ignored }
        let start = pinchStart ?? shown(in: size)
        pinchStart = start
        viewport = start.zoomed(
          by: value.magnification, around: Vec2(value.startLocation), limits: zoomLimits(in: size)
        )
      }
  }

  private func begin(at point: Vec2) -> Drag {
    let shown = shown(in: size)
    let spot = shown.toPlan(point)
    if let marking, let end = marking.nearestEnd(to: spot, within: 32 / shown.scale) {
      return .moving(end, by: marking.ends[end] - spot)
    }
    return .panning(from: shown, at: point)
  }

  private func frame(_ view: PlanViewport) -> CGRect {
    CGRect(
      x: view.offset.x, y: view.offset.y, width: image.size.width * view.scale, height: image.size.height * view.scale
    )
  }

  private func draw(
    _ line: PhotoLine, _ value: DimensionValue?, color: Color, shown: PlanViewport, in context: GraphicsContext
  ) {
    let (start, end) = (shown.toScreen(line.start), shown.toScreen(line.end))
    let path = Path([start, end], isClosed: false)
    context.stroke(path, with: .color(.black.opacity(0.5)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
    context.stroke(
      path, with: .color(color),
      style: StrokeStyle(lineWidth: 2.5, lineCap: .butt, dash: value?.isConfirmed == true ? [] : [6, 5])
    )
    guard let value else { return }
    let label = context.resolve(
      Text(verbatim: "\(value.isConfirmed ? "" : "≈\u{2009}")\(value.number)\u{2009}\(value.unit)")
        .font(.system(size: textSize, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(.ink)
    )
    let text = label.measure(in: CGSize(width: 1000, height: 1000))
    let center = (start + end) / 2
    let box = CGRect(
      x: center.x - text.width / 2 - 8, y: center.y - text.height / 2 - 4, width: text.width + 16, height: text.height + 8
    )
    context.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(.surface))
    context.draw(label, at: CGPoint(center), anchor: .center)
  }

  private func drawEnd(at point: Vec2, in context: GraphicsContext) {
    let ring = Path(ellipseIn: box(point, radius: 14))
    context.stroke(ring, with: .color(.black.opacity(0.5)), lineWidth: 6)
    context.stroke(ring, with: .color(.white), lineWidth: 3)
    context.fill(Path(ellipseIn: box(point, radius: 2.5)), with: .color(.laser))
  }

  private func drawLoupe(
    _ picture: GraphicsContext.ResolvedImage, over spot: Vec2, shown: PlanViewport, size: CGSize, in context: GraphicsContext
  ) {
    let radius = 56.0
    let isLeft = shown.toScreen(spot).x < size.width / 2
    let center = Vec2(isLeft ? size.width - radius - Space.l : radius + Space.l, radius + Space.l)
    let circle = Path(ellipseIn: box(center, radius: radius))
    let scale = shown.scale * 3
    var inside = context
    inside.clip(to: circle)
    inside.fill(circle, with: .color(.black))
    inside.draw(picture, in: frame(PlanViewport(scale: scale, offset: center - spot * scale)))
    for arm in [Vec2(10, 0), Vec2(0, 10)] {
      inside.stroke(Path([center - arm, center + arm], isClosed: false), with: .color(.laser), lineWidth: 2)
    }
    context.stroke(circle, with: .color(.white), lineWidth: 3)
  }

  private func box(_ center: Vec2, radius: Double) -> CGRect {
    CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
  }
}
