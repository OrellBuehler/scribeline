import Foundation
import ScribelineStore

package struct PlanViewport: Hashable, Sendable {
  package var origin: CGPoint
  package var zoom: Double

  package init(origin: CGPoint = .zero, zoom: Double = 1) {
    self.origin = origin
    self.zoom = zoom
  }

  package func viewPoint(for point: PagePoint) -> CGPoint {
    CGPoint(x: origin.x + point.x * zoom, y: origin.y + point.y * zoom)
  }

  package func pagePoint(for point: CGPoint) -> PagePoint {
    PagePoint(x: (point.x - origin.x) / zoom, y: (point.y - origin.y) / zoom)
  }
}
