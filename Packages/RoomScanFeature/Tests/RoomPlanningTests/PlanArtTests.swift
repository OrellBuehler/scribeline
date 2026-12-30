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
    let points = art.items.flatMap { item -> [Vec2] in
      switch item {
      case .fill(let points, _), .line(let points, _, _, _): points
      case .dot(let point, _, _), .text(_, let point, _, _, _, _): [point]
      }
    }
    #expect(points.allSatisfy { (0...360).contains($0.x) && (0...320).contains($0.y) })
  }

  @Test func confirmedLinesAreSolidAndEstimatesDashed() throws {
    let state = try sample()
    let (art, viewport) = art(state)
    for i in state.draft.walls.indices {
      let length = state.draft.length(of: i) * viewport.scale
      let lines = art.items.compactMap { item -> Bool? in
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
      art.items.count {
        switch $0 {
        case .fill(_, .active), .line(_, .active, _, _): true
        default: false
        }
      }
    }
    #expect(count(calm) == 0)
    #expect(count(active) == 4)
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
    let body = items.map { item in
      switch item {
      case .fill(let points, let ink):
        "<polygon points='\(list(points))' fill='\(color(ink))'/>"
      case .line(let points, let ink, let width, let isDashed):
        "<polyline points='\(list(points))' fill='none' stroke='\(color(ink))' stroke-width='\(width)'\(isDashed ? " stroke-dasharray='4 4'" : "")/>"
      case .dot(let center, let radius, let ink):
        "<circle cx='\(center.x)' cy='\(center.y)' r='\(radius)' fill='\(color(ink))'/>"
      case .text(let text, let center, let angle, let size, let ink, _):
        "<text transform='translate(\(center.x) \(center.y)) rotate(\(angle * 180 / .pi))' text-anchor='middle' dominant-baseline='central' font-family='sans-serif' font-weight='600' font-size='\(size)' fill='\(color(ink))'>\(text)</text>"
      }
    }
    return "<svg xmlns='http://www.w3.org/2000/svg' width='360' height='320' style='background:#fff'>\(body.joined())</svg>"
  }
}
