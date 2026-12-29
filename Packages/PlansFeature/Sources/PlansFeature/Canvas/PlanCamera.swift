import Observation
import PlanData
import ScribelineCore

@MainActor @Observable final class PlanCamera {
  var viewport = PlanViewport()
  var center = PagePoint(x: 0, y: 0)
}
