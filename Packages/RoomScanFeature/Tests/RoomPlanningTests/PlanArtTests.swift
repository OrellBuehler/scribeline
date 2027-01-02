import Foundation
import ScribelineStore
import Testing

@testable import RoomPlanning

@Suite struct PlanArtTests {
  private func art(
    _ state: RoomPlanState, size: Vec2 = Vec2(360, 320), selection: PlanSelection? = nil
  ) -> (art: PlanArt, viewport: PlanViewport) {
    let viewport = PlanViewport(fitting: state.draft.bounds, in: size, padding: PlanArt.margin(textSize: 13))
    var art = PlanArt(state.draft, viewport: viewport, selection: selection)
    art.addDimensions(of: state, textSize: 13) {
      $0.status == .confirmed ? $0.length.formatted(.millimeters) : "≈ " + $0.length.formatted(.meters)
    }
    art.addLetters(size: 13)
    return (art, viewport)
  }

  private func sample() throws -> RoomPlanState {
    var state = try #require(RoomPlanState(room: SampleData.livingRoom, measurements: SampleData.measurements))
    state.addMissingEstimates()
    return state
  }

  @Test func everythingStaysInsideTheView() throws {
    let (art, _) = art(try sample())
    let points = art.everything.flatMap { item -> [Vec2] in
      switch item {
      case .fill(let points, _), .line(let points, _, _, _): points
      case .dot(let point, _, _): [point]
      case .text(let label): [label.center]
      }
    }
    #expect(points.allSatisfy { (0...360).contains($0.x) && (0...320).contains($0.y) })
  }

  @Test func confirmedLinesAreSolidAndEstimatesDashed() throws {
    let state = try sample()
    let (art, viewport) = art(state)
    for i in state.draft.walls.indices {
      let length = state.draft.length(of: i) * viewport.scale
      let lines = art.everything.compactMap { item -> Bool? in
        guard case .line(let ends, let ink, 1.5, let isDashed) = item, ink == .wall || ink == .estimate,
          abs(ends[0].distance(to: ends[1]) - length) < 0.01,
          abs((ends[1] - ends[0]).normalized.dot(state.draft.direction(of: i)) - 1) < 1e-6
        else { return nil }
        return isDashed
      }
      #expect(lines.contains(!state.isConfirmed(.wallLength(state.draft.walls[i].id))))
    }
  }

  @Test(arguments: [0, 0.4, 1.5, .pi / 2, 2, .pi, -0.4, -.pi / 2, -2, -3])
  func textNeverStandsOnItsHead(angle: Double) {
    let turned = PlanArt.readable(angle)
    #expect(turned >= -.pi / 2 - 1e-6 && turned < .pi / 2)
    #expect(abs(sin(turned - angle)) < 1e-9)
  }

  @Test func theSelectionIsTheOnlyActivePart() throws {
    let state = try sample()
    let (calm, _) = art(state)
    let (active, _) = art(state, selection: .wall(state.draft.walls[2].id))
    func count(_ art: PlanArt) -> Int {
      art.everything.count {
        switch $0 {
        case .fill(_, .active), .line(_, .active, _, _): true
        default: false
        }
      }
    }
    #expect(count(calm) == 0)
    #expect(count(active) == 6)
  }

  private static let shapes: [String: [Vec2]] = [
    "corner": [(0, 0), (5200, 0), (5200, 3800), (3100, 3800), (3100, 4600), (0, 4600)].map { Vec2($0.0, $0.1) },
    "stairs": [(0, 0), (5000, 0), (5000, 1200), (3600, 1200), (3600, 2500), (2000, 2500), (2000, 4000), (0, 4000)]
      .map { Vec2($0.0, $0.1) },
    "notch": [(0, 0), (1500, 0), (1500, 900), (3200, 900), (3200, 0), (5000, 0), (5000, 4000), (0, 4000)]
      .map { Vec2($0.0, $0.1) },
    "cross": [
      (1500, 0), (3500, 0), (3500, 1300), (5000, 1300), (5000, 2700), (3500, 2700), (3500, 4000), (1500, 4000),
      (1500, 2700), (0, 2700), (0, 1300), (1500, 1300),
    ].map { Vec2($0.0, $0.1) },
    "bay": [(0, 700), (1600, 700), (2300, 0), (3500, 0), (4200, 700), (5800, 700), (5800, 4000), (0, 4000)]
      .map { Vec2($0.0, $0.1) },
    "slot": [(0, 0), (1900, 0), (1900, 2200), (3100, 2200), (3100, 0), (5000, 0), (5000, 4000), (0, 4000)]
      .map { Vec2($0.0, $0.1) },
    "slanted": [(0, 0), (4000, 0), (5200, 1200), (5200, 3000), (3000, 3000), (2200, 4200), (0, 4200)]
      .map { Vec2($0.0, $0.1) },
  ]

  @Test(arguments: shapes.keys.sorted(), [0, 0.02]) func dimensionsStayClearOfEachOtherAndTheRoom(
    shape: String, turn: Double
  ) throws {
    let corners = try #require(Self.shapes[shape]).enumerated().map { i, corner in
      corner.rotated(by: turn) + Vec2(angle: Double(i) * 2) * (turn * 400)
    }
    let state = RoomPlanState(
      projectID: UUID(), roomID: UUID(), draft: RoomDraft(corners: corners, height: 2400), isScanned: true
    )
    let (art, viewport) = art(state)
    if let folder = ProcessInfo.processInfo.environment["PLAN_PREVIEW_DIR"] {
      try art.svg.write(toFile: "\(folder)/\(shape)\(turn == 0 ? "" : "-crooked").svg", atomically: true, encoding: .utf8)
    }
    let lines = art.everything.compactMap { item -> [Vec2]? in
      guard case .line(let ends, .estimate, 1.5, true) = item else { return nil }
      let inset = (ends[1] - ends[0]).normalized
      return [ends[0] + inset, ends[1] - inset]
    }
    let room = state.draft.corners.map(viewport.toScreen)
    let walls = room.indices.map { [room[$0], room[($0 + 1) % room.count]] }
    #expect(lines.count == walls.count)
    for (i, line) in lines.enumerated() {
      for other in lines[(i + 1)...] + walls {
        let crosses = Polygon.segmentsTouch(line[0], line[1], other[0], other[1])
        #expect(!crosses, "\(line) \(other)")
      }
    }
  }

  @Test(arguments: [(300.0, 6), (1200, 8)]) func slotsAreMeasuredWhenThereIsSpace(width: Double, dimensions: Int) {
    let corners = [
      Vec2(0, 0), Vec2(1500, 0), Vec2(1500, 2200), Vec2(1500 + width, 2200), Vec2(1500 + width, 0), Vec2(5000, 0),
      Vec2(5000, 4000), Vec2(0, 4000),
    ]
    let (art, _) = art(RoomPlanState(
      projectID: UUID(), roomID: UUID(), draft: RoomDraft(corners: corners, height: 2400), isScanned: true
    ))
    #expect(art.dimensions.count == dimensions)
  }

  @Test func tinyWallsHaveNoDimension() {
    let corners = [Vec2(0, 0), Vec2(4000, 0), Vec2(4000, 2000), Vec2(3950, 2000), Vec2(3950, 3000), Vec2(0, 3000)]
    let (art, _) = art(RoomPlanState(
      projectID: UUID(), roomID: UUID(), draft: RoomDraft(corners: corners, height: 2400), isScanned: true
    ))
    #expect(art.dimensions.count == 5)
  }

  @Test func writesPreviewWhenAsked() throws {
    guard let folder = ProcessInfo.processInfo.environment["PLAN_PREVIEW_DIR"] else { return }
    let state = try sample()
    for (name, selection) in [("calm", nil), ("wall", PlanSelection.wall(state.draft.walls[1].id))] {
      var (art, _) = art(state, selection: selection)
      if selection != nil { art.addHandles() }
      try art.svg.write(toFile: "\(folder)/\(name).svg", atomically: true, encoding: .utf8)
    }
  }
}

extension PlanArt {
  var everything: [Item] { items + dimensions.flatMap { $0.lines + [.text($0.label)] } }

  var svg: String {
    func color(_ ink: Ink) -> String {
      switch ink {
      case .floor: "#F1F4F6"
      case .wall: "#1D3B48"
      case .blank: "#FFFFFF"
      case .text: "#14272F"
      case .secondary: "#50636C"
      case .estimate: "#708590"
      case .active: "#E5183F"
      case .activeText: "#C81034"
      }
    }
    func list(_ points: [Vec2]) -> String { points.map { "\($0.x),\($0.y)" }.joined(separator: " ") }
    let body = everything.map { item in
      switch item {
      case .fill(let points, let ink):
        "<polygon points='\(list(points))' fill='\(color(ink))'/>"
      case .line(let points, let ink, let width, let isDashed):
        "<polyline points='\(list(points))' fill='none' stroke='\(color(ink))' stroke-width='\(width)'\(isDashed ? " stroke-dasharray='4 4'" : "")/>"
      case .dot(let center, let radius, let ink):
        "<circle cx='\(center.x)' cy='\(center.y)' r='\(radius)' fill='\(color(ink))'/>"
      case .text(let label):
        "<text transform='translate(\(label.center.x) \(label.center.y)) rotate(\(label.angle * 180 / .pi))' text-anchor='middle' dominant-baseline='central' font-family='sans-serif' font-weight='600' font-size='\(label.size)' fill='\(color(label.ink))'>\(label.text)</text>"
      }
    }
    return "<svg xmlns='http://www.w3.org/2000/svg' width='360' height='320' style='background:#fff'>\(body.joined())</svg>"
  }
}
