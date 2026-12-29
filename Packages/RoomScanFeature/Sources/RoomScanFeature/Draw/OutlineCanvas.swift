import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

struct OutlineCanvas: View {
  @Binding var sketch: RoomSketch

  @State private var size = CGSize.zero
  @State private var target: Vec2?
  @State private var crosses = false
  @GestureState private var isDrawing = false

  private var outline: DrawnOutline { sketch.outline }

  var body: some View {
    VStack(spacing: 0) {
      canvas
      controls
        .padding(Space.l)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(.canvas)
    }
    .onChange(of: outline.corners.count) { crosses = false }
  }

  private var canvas: some View {
    Canvas { context, size in
      let view = viewport
      drawGrid(context, size, view)
      let corners = outline.corners.map(view.toScreen)
      if sketch.isClosed { context.fill(Path(corners, isClosed: true), with: .color(.canvas)) }
      context.stroke(
        Path(corners, isClosed: sketch.isClosed), with: .color(.action),
        style: StrokeStyle(lineWidth: PlanArt.wallThickness, lineCap: .round, lineJoin: .round)
      )
      if let last = corners.last, let target, !sketch.isClosed {
        let end = view.toScreen(target)
        context.stroke(
          Path([last, end], isClosed: false), with: .color(.laser),
          style: StrokeStyle(lineWidth: 3, lineCap: .round)
        )
        let length = Length.millimeters(outline.corners[corners.count - 1].distance(to: target))
        context.draw(
          Text(verbatim: "≈\u{2009}\(length.formatted(.meters))")
            .font(.headline).monospacedDigit().foregroundStyle(.laserText),
          at: CGPoint((last + end) / 2 + Vec2(0, -22))
        )
      }
      for (i, corner) in corners.enumerated() {
        let radius = i == 0 && outline.canClose && !sketch.isClosed ? 11.0 : 6.0
        let box = CGRect(x: corner.x - radius, y: corner.y - radius, width: 2 * radius, height: 2 * radius)
        context.fill(Path(ellipseIn: box), with: .color(i == 0 && radius > 6 ? .laser : .action))
      }
    }
    .background(.surface)
    .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
    .contentShape(.rect)
    .gesture(drawing)
    .onChange(of: isDrawing) { if !isDrawing { target = nil } }
    .accessibilityElement()
    .accessibilityLabel(Text("Drawing area", bundle: .module))
    .accessibilityHint(Text("Rectangle and L-shape can be typed in instead.", bundle: .module))
  }

  @ViewBuilder private var controls: some View {
    if outline.corners.count < 2 {
      Text("Tap where the room has corners, one after the other. Tap the first corner again to finish.", bundle: .module)
        .font(.subheadline)
        .foregroundStyle(.inkSecondary)
    }
    if outline.corners.count > 1, !sketch.isClosed {
      LengthField(
        title: text("Last wall"),
        prompt: outline.corners.suffix(2).first.map {
          .millimeters($0.distance(to: outline.corners[outline.corners.count - 1]).rounded())
        },
        length: Binding {
          outline.lastLength.map { Length.millimeters($0) }
        } set: {
          crosses = !sketch.outline.setLastLength($0?.millimeters)
        }
      )
      .id(outline.corners.count)
      if crosses {
        Text("The walls would cross", bundle: .module)
          .font(.footnote)
          .foregroundStyle(.laserText)
      }
    }
    if sketch.isClosed {
      LengthField(
        title: text("Ceiling height"), prompt: .millimeters(RoomSketch.usualHeight), length: $sketch.lengths[.height]
      )
    }
    if !outline.corners.isEmpty {
      Button(action: undo) {
        Label { Text("Undo", bundle: .module) } icon: { Image(systemName: "arrow.uturn.backward") }
      }
      .buttonStyle(.sideAction)
    }
  }

  private var viewport: PlanViewport {
    let points = outline.corners + [.zero, Vec2(6000, 5000)]
    let low = Vec2(points.map(\.x).min()!, points.map(\.y).min()!)
    let high = Vec2(points.map(\.x).max()!, points.map(\.y).max()!)
    return PlanViewport(fitting: (low, high), in: Vec2(size), padding: 40)
  }

  private var drawing: some Gesture {
    DragGesture(minimumDistance: 0)
      .updating($isDrawing) { _, isDrawing, _ in isDrawing = true }
      .onChanged { target = snapped($0.location) }
      .onEnded { value in
        guard !sketch.isClosed else { return }
        if sketch.outline.add(snapped(value.location)) { sketch.isClosed = true }
      }
  }

  private func snapped(_ location: CGPoint) -> Vec2 {
    let view = viewport
    return outline.snapped(view.toPlan(Vec2(location)), tolerance: 22 / view.scale)
  }

  private func undo() {
    if sketch.isClosed { sketch.isClosed = false } else { sketch.outline.removeLast() }
  }

  private func drawGrid(_ context: GraphicsContext, _ size: CGSize, _ view: PlanViewport) {
    let low = view.toPlan(.zero)
    let high = view.toPlan(Vec2(size))
    var grid = Path()
    for x in stride(from: (low.x / 1000).rounded(.up) * 1000, through: high.x, by: 1000) {
      let at = view.toScreen(Vec2(x, 0)).x
      grid.move(to: CGPoint(x: at, y: 0))
      grid.addLine(to: CGPoint(x: at, y: size.height))
    }
    for y in stride(from: (low.y / 1000).rounded(.up) * 1000, through: high.y, by: 1000) {
      let at = view.toScreen(Vec2(0, y)).y
      grid.move(to: CGPoint(x: 0, y: at))
      grid.addLine(to: CGPoint(x: size.width, y: at))
    }
    context.stroke(grid, with: .color(.hairline), lineWidth: 1)
  }
}
