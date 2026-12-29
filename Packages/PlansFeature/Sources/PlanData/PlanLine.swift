import ScribelineStore

package struct PlanLine: Hashable, Sendable {
  package var start: PagePoint
  package var end: PagePoint

  package init(start: PagePoint, end: PagePoint) {
    self.start = start
    self.end = end
  }

  package var length: Double {
    start.distance(to: end)
  }

  package var midpoint: PagePoint {
    PagePoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
  }
}

package struct PlanSize: Hashable, Sendable {
  package var width: Double
  package var height: Double

  package init(width: Double, height: Double) {
    self.width = width
    self.height = height
  }

  package var center: PagePoint {
    PagePoint(x: width / 2, y: height / 2)
  }

  package func clamp(_ point: PagePoint) -> PagePoint {
    PagePoint(x: min(max(point.x, 0), width), y: min(max(point.y, 0), height))
  }
}
