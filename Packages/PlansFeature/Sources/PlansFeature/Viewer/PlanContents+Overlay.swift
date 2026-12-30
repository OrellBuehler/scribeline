import PlanData
import ScribelineStore
import ScribelineUI

extension PlanContents.Value {
  var distances: [PlanDistance] {
    estimates.compactMap { measurement in
      guard case .pageLine(let start, let end) = measurement.placement else { return nil }
      return PlanDistance(
        id: measurement.id,
        name: measurement.label,
        line: PlanLine(start: start, end: end),
        value: DimensionValue(latest(measurement))
      )
    }
  }

  var markers: [PlanPinMarker] {
    let current = steps.firstIndex { !$0.isDone }
    return pins.compactMap { pin in
      guard let index = steps.firstIndex(where: { $0.id == pin.stepID }) else { return nil }
      return PlanPinMarker(
        id: pin.id,
        stepID: pin.stepID,
        point: pin.point,
        title: steps[index].title,
        number: index + 1,
        state: steps[index].isDone ? .done : index == current ? .current : .upcoming
      )
    }
  }
}
