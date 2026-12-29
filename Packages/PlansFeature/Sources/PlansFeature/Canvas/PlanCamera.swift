import Observation
import PlanData
import ScribelineStore

@MainActor @Observable final class PlanCamera {
  private(set) var viewport = PlanViewport()
  private(set) var center = PagePoint(x: 0, y: 0)
  private(set) var hasMoved = false

  func move(to center: PagePoint, viewport: PlanViewport) {
    self.center = center
    self.viewport = viewport
    hasMoved = true
  }
}
