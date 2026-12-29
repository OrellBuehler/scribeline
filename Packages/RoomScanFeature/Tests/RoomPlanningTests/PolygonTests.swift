import Testing
@testable import RoomPlanning

@Suite struct PolygonTests {
  @Test func areaAndCentroid() {
    #expect(Polygon.signedArea(ScanFixture.rectangle) == 12_000_000)
    #expect(Polygon.signedArea(ScanFixture.rectangle.reversed()) == -12_000_000)
    #expect(Polygon.centroid(ScanFixture.rectangle).distance(to: Vec2(2000, 1500)) < 1e-6)
  }

  @Test func triangulationCoversTheWholeOutline() {
    var generator = SeededGenerator(state: 1)
    for _ in 0..<200 {
      let count = Int.random(in: 3...14, using: &generator)
      let star = (0..<count).map { i in
        Vec2(angle: 2 * .pi * Double(i) / Double(count)) * Double.random(in: 500...4000, using: &generator)
      }
      for outline in [star, star.reversed()] {
        let t = Polygon.triangulate(outline)
        #expect(t.count == 3 * (count - 2))
        let sum = stride(from: 0, to: t.count, by: 3).reduce(0.0) {
          let area = Polygon.signedArea([outline[t[$1]], outline[t[$1 + 1]], outline[t[$1 + 2]]])
          #expect(area >= -1e-6)
          return $0 + area
        }
        #expect(abs(sum - abs(Polygon.signedArea(outline))) < 1e-3)
      }
    }
  }

  @Test func triangulatesCollinearCorners() {
    let outline = [Vec2(0, 0), Vec2(1, 0), Vec2(2, 0), Vec2(2, 1), Vec2(2, 2), Vec2(0, 2)]
    let t = Polygon.triangulate(outline)
    let sum = stride(from: 0, to: t.count, by: 3).reduce(0.0) {
      $0 + Polygon.signedArea([outline[t[$1]], outline[t[$1 + 1]], outline[t[$1 + 2]]])
    }
    #expect(abs(sum - 4) < 1e-9)
  }

  @Test func detectsCrossingOutlines() {
    #expect(Polygon.isSimple(ScanFixture.lShape))
    #expect(!Polygon.isSimple([Vec2(0, 0), Vec2(1, 1), Vec2(1, 0), Vec2(0, 1)]))
    #expect(!Polygon.isSimple([Vec2(0, 0), Vec2(2, 0), Vec2(1, 0)]))
    #expect(!Polygon.isSimple([Vec2(0, 0), Vec2(0, 0), Vec2(1, 0), Vec2(1, 1)]))
  }
}
