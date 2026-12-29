import Foundation
import Testing
@testable import RoomPlanning

@Suite struct OutlineSolverTests {
  func lengths(_ c: [Vec2]) -> [Double] { c.indices.map { c[$0].distance(to: c[($0 + 1) % c.count]) } }

  @Test func confirmedWallMovesTheOppositeWallAndKeepsRightAngles() throws {
    let solution = try OutlineSolver.solve(corners: ScanFixture.rectangle, confirmed: [3920, nil, nil, nil])
    let l = lengths(solution.corners)
    #expect(abs(l[0] - 3920) < 1e-6)
    #expect(abs(l[2] - 3920) < 1e-6)
    #expect(abs(l[1] - 3000) < 1e-6)
    #expect(solution.largestTurn == 0)
  }

  @Test func outOfSquareRoomTurnsWallsInsteadOfStretchingThem() throws {
    let solution = try OutlineSolver.solve(corners: ScanFixture.rectangle, confirmed: [4000, nil, 3980, nil])
    let l = lengths(solution.corners)
    #expect(abs(l[0] - 4000) < 1e-3)
    #expect(abs(l[2] - 3980) < 1e-3)
    #expect(abs(l[1] - 3000) < 5)
    #expect(abs(l[3] - 3000) < 5)
    #expect(solution.largestTurn > 0 && solution.largestTurn < 0.02)
  }

  @Test func nearlyParallelFreeWallsAreNotStretched() throws {
    let skewed = [Vec2(0, 0), Vec2(4000, 0), Vec2(4030, 3000), Vec2(0, 3000)]
    let solution = try OutlineSolver.solve(corners: skewed, confirmed: [4000, nil, 4000, nil])
    let l = lengths(solution.corners)
    #expect(abs(l[0] - 4000) < 1e-3)
    #expect(abs(l[2] - 4000) < 1e-3)
    #expect(abs(l[1] - 3000) < 30)
  }

  @Test func allWallsConfirmed() throws {
    let confirmed = [4010.0, 2990, 3985, 3012]
    let solution = try OutlineSolver.solve(corners: ScanFixture.rectangle, confirmed: confirmed)
    for (a, b) in zip(lengths(solution.corners), confirmed) { #expect(abs(a - b) < 1e-2) }
  }

  @Test func impossibleLengthsAreReported() {
    #expect(throws: OutlineConflict.doesNotClose(gap: 1000)) {
      try OutlineSolver.solve(corners: ScanFixture.rectangle, confirmed: [10000, 3000, 3000, 3000])
    }
  }

  @Test func randomRoomsKeepEveryConfirmedLength() throws {
    var generator = SeededGenerator(state: 7)
    var solved = 0
    for _ in 0..<500 {
      let truth = Bool.random(using: &generator) ? ScanFixture.rectangle : ScanFixture.lShape
      let scanned = truth.map {
        $0 + Vec2(Double.random(in: -80...80, using: &generator), Double.random(in: -80...80, using: &generator))
      }
      let confirmed = lengths(truth).map { Bool.random(using: &generator) ? $0 : nil }
      let solution = try OutlineSolver.solve(corners: scanned, confirmed: confirmed)
      for (length, wanted) in zip(lengths(solution.corners), confirmed) {
        if let wanted { #expect(abs(length - wanted) < 1e-2) }
      }
      for (a, b) in zip(solution.corners, scanned) { #expect(a.distance(to: b) < 600) }
      solved += 1
    }
    #expect(solved == 500)
  }
}
