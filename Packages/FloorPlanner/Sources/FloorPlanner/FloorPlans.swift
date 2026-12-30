import ScribelineCore

struct FloorPlans: Hashable, Sendable {
  private let byDirection: [LayingDirection: FloorPlan]

  init(shape: RoomShape, covering: FloorCovering) throws(FloorPlanError) {
    var plans: [LayingDirection: FloorPlan] = [:]
    for direction in LayingDirection.allCases {
      var covering = covering
      covering.direction = direction
      plans[direction] = try FloorPlan(shape: shape, covering: covering)
    }
    byDirection = plans
  }

  subscript(direction: LayingDirection) -> FloorPlan { byDirection[direction]! }

  @concurrent static func calculate(
    shape: RoomShape, covering: FloorCovering
  ) async -> Result<FloorPlans, FloorPlanError> {
    Result { () throws(FloorPlanError) in try FloorPlans(shape: shape, covering: covering) }
  }
}
