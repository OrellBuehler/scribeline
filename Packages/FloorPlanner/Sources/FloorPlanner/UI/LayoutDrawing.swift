#if os(iOS)
import ScribelineUI
import SwiftUI

struct LayoutDrawing: View {
  let plan: FloorPlan
  let isConfirmed: Bool

  private let margin = 2.0
  private let badge = 11.0

  var body: some View {
    let xs = plan.outline.xRange
    let ys = plan.outline.yRange
    let width = xs.upperBound - xs.lowerBound
    let height = ys.upperBound - ys.lowerBound

    Canvas { context, size in
      let canvasWidth = Double(size.width)
      let canvasHeight = Double(size.height)
      let scale = min((canvasWidth - 2 * margin) / width, (canvasHeight - 2 * margin) / height)
      let left = (canvasWidth - width * scale) / 2
      let top = (canvasHeight - height * scale) / 2

      func place(_ point: Point) -> CGPoint {
        CGPoint(x: left + (point.x - xs.lowerBound) * scale, y: top + (point.y - ys.lowerBound) * scale)
      }
      func polygon(_ points: [Point]) -> Path {
        Path { path in
          path.addLines(points.map(place))
          path.closeSubpath()
        }
      }

      let room = polygon(plan.outline.points)
      context.drawLayer { layer in
        layer.clip(to: room)
        for row in plan.rows {
          for piece in row.runs.joined() {
            let board = polygon(plan.corners(of: piece, in: row))
            layer.fill(board, with: .color(.sunken))
            layer.stroke(board, with: .color(.mark.opacity(0.6)), lineWidth: 0.75)
          }
        }
        if plan.direction != .diagonal {
          for row in Set([plan.rows.first, plan.rows.last]).compactMap(\.self) where row.isRipped {
            for run in row.runs {
              guard let first = run.first, let last = run.last else { continue }
              let start = plan.corners(of: first, in: row)
              let end = plan.corners(of: last, in: row)
              let strip = polygon([start[0], end[1], end[2], start[3]])
              layer.fill(strip, with: .color(.hairline))
              layer.stroke(strip, with: .color(.action), lineWidth: 2)
            }
          }
        }
      }
      context.stroke(
        room,
        with: .color(isConfirmed ? .action : .mark),
        style: StrokeStyle(lineWidth: 2.5, lineJoin: .round, dash: isConfirmed ? [] : [5, 4])
      )

      for row in [plan.rows.first, plan.rows.last].compactMap(\.self) {
        guard let piece = row.runs.first?.first else { continue }
        let start = plan.corners(of: piece, in: row)
        let toward = (start[1] - start[0]) * (1 / piece.length)
        let middle = place((start[0] + start[3]) * 0.5)
        let x = Double(middle.x) + toward.x * badge
        let y = Double(middle.y) + toward.y * badge
        let center = CGPoint(
          x: min(max(x, badge), canvasWidth - badge), y: min(max(y, badge), canvasHeight - badge))
        context.fill(
          Path(ellipseIn: CGRect(x: center.x - badge, y: center.y - badge, width: 2 * badge, height: 2 * badge)),
          with: .color(.action)
        )
        context.draw(
          Text(verbatim: "\(row.number)").font(.system(size: badge, weight: .bold)).foregroundStyle(Color.onAction),
          at: center
        )
      }
    }
    .aspectRatio(width / height, contentMode: .fit)
    .frame(maxWidth: .infinity, maxHeight: 340)
    .accessibilityElement()
    .accessibilityLabel(Text("Drawing of the floor with \(plan.rows.count) rows", bundle: .module))
  }
}
#endif
