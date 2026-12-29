import Observation
import PlanData
import ScribelineStore

@MainActor @Observable final class PlanCamera {
  var viewport = PlanViewport()
  var center = PagePoint(x: 0, y: 0)
}
