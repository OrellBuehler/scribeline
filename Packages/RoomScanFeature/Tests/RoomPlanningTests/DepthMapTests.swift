import Foundation
import ScribelineStore
import Testing

@testable import RoomPlanning

@Suite struct DepthMapTests {
  static let lens = DepthMap.Lens(focal: Vec2(300, 300), center: Vec2(160, 120))

  static func map(lens: DepthMap.Lens = lens, _ depth: (Vec2) -> Double) -> DepthMap {
    let meters = (0..<240).flatMap { y in
      (0..<320).map { x in Float(depth(Vec2(Double(x) + 0.5, Double(y) + 0.5))) }
    }
    return DepthMap(width: 320, height: 240, meters: meters, lens: lens)!
  }

  static func spot(of p: SIMD3<Double>) -> Vec2 {
    Vec2((p.x / p.z * 300 + 160) / 320, (p.y / p.z * 300 + 120) / 240)
  }

  @Test func measuresOnAWallStraightAhead() throws {
    let map = Self.map { _ in 2.5 }
    let length = try #require(map.length(from: Self.spot(of: [-1, 0, 2.5]), to: Self.spot(of: [1, 0.6, 2.5])))
    #expect(abs(length.length.meters - hypot(2, 0.6)) < 0.001)
    #expect(length.doubts.isEmpty)
  }

  @Test func measuresOnASlantedWall() throws {
    let slope = 0.7
    let map = Self.map { p in 3 / (1 - slope * (p.x - 160) / 300) }
    let a = SIMD3(-0.8, 0.2, 3 - 0.8 * slope)
    let b = SIMD3(0.9, -0.3, 3 + 0.9 * slope)
    let length = try #require(map.length(from: Self.spot(of: a), to: Self.spot(of: b)))
    let span = b - a
    #expect(abs(length.length.meters - (span * span).sum().squareRoot()) < 0.01)
  }

  @Test func takesTheNearSurfaceAtAnEdge() throws {
    let map = Self.map { $0.x < 200 ? 1.5 : 3 }
    let point = try #require(map.point(at: Vec2(200.5 / 320, 0.5)))
    #expect(abs(point.position.z - 1.5) < 0.001)
    #expect(point.isOnEdge)
    let length = try #require(map.length(from: Vec2(0.2, 0.5), to: Vec2(200.5 / 320, 0.5)))
    #expect(length.doubts == [.edge])
  }

  @Test func oneStraySampleDoesNotWin() throws {
    let map = Self.map { $0 == Vec2(161.5, 121.5) ? 0.6 : 2 + ($0.x - 160.5) / 100 }
    let point = try #require(map.point(at: Vec2(160.5 / 320, 120.5 / 240)))
    #expect(abs(point.position.z - 2) < 0.001)
    #expect(point.isOnEdge)
  }

  @Test func measuresACornerFromJustOutside() throws {
    let meters = (0..<576).flatMap { y in
      (0..<768).map { x in (300..<500).contains(x) && (200..<400).contains(y) ? Float(1.5) : 3 }
    }
    let lens = DepthMap.Lens(focal: Vec2(550, 550), center: Vec2(384, 288))
    let map = try #require(DepthMap(width: 768, height: 576, meters: meters, lens: lens))
    let (left, right) = (Vec2(299.5 / 768, 199.5 / 576), Vec2(500.5 / 768, 199.5 / 576))
    let length = try #require(map.length(from: left, to: right))
    #expect(abs(length.length.meters - 201 / 550.0 * 1.5) < 0.001)
    #expect(length.doubts == [.edge])
    #expect(map.point(at: Vec2(297.5 / 768, 197.5 / 576))?.isOnEdge == true)
  }

  @Test func ignoresHolesButNotEmptyAreas() {
    let speckled = Self.map { Int($0.x + $0.y).isMultiple(of: 3) ? .nan : 2 }
    #expect(speckled.point(at: Vec2(0.5, 0.5))?.position.z == 2)
    #expect(Self.map { _ in .nan }.point(at: Vec2(0.5, 0.5)) == nil)
    #expect(Self.map { _ in 12 }.point(at: Vec2(0.5, 0.5)) == nil)
    #expect(speckled.point(at: Vec2(1.5, 0.5)) == nil)
  }

  @Test func marksFarAndShortLengths() {
    #expect(Self.map { _ in 6 }.length(from: Vec2(0.2, 0.5), to: Vec2(0.8, 0.5))?.doubts == [.far])
    #expect(Self.map { _ in 1 }.length(from: Vec2(0.5, 0.5), to: Vec2(0.55, 0.5))?.doubts == [.short])
  }

  @Test func usesTheRightFocalLengthForEachDirection() throws {
    let lens = DepthMap.Lens(focal: Vec2(1000, 1200), center: Vec2(700, 450), distortionCenter: Vec2(660, 470))
      .scaled(from: Vec2(1280, 960), to: Vec2(320, 240))
    #expect(lens == DepthMap.Lens(focal: Vec2(250, 300), center: Vec2(175, 112.5), distortionCenter: Vec2(165, 117.5)))
    let point = try #require(Self.map(lens: lens) { _ in 2 }.point(at: Vec2(0.25, 0.75)))
    #expect(abs(point.position.x - (80 - 175) / 250.0 * 2) < 1e-9)
    #expect(abs(point.position.y - (180 - 112.5) / 300.0 * 2) < 1e-9)
  }

  @Test func straightensAroundItsOwnCenterAndBetweenSteps() {
    let lens = DepthMap.Lens(
      focal: Vec2(300, 300), center: Vec2(160, 120), distortionCenter: Vec2(120, 90), straightening: [0, 0.1, 0.3]
    )
    let map = Self.map(lens: lens) { _ in 2 }
    #expect(map.straightened(Vec2(120, 90)) == Vec2(120, 90))
    #expect(map.straightened(Vec2(320, 240)).distance(to: Vec2(120 + 200 * 1.3, 90 + 150 * 1.3)) < 1e-5)
    #expect(map.straightened(Vec2(182.5, 90)).distance(to: Vec2(120 + 62.5 * 1.05, 90)) < 1e-5)
    #expect(map.straightened(Vec2(120, 277.5)).distance(to: Vec2(120, 90 + 187.5 * 1.2)) < 1e-5)
  }

  @Test func removesTheDistortionOfTheLens() throws {
    let stretch = 0.02
    let table = (0..<64).map { i in
      let radius = Double(i) / 63
      return Float(1 / (1 - stretch * radius * radius) - 1)
    }
    let map = Self.map(lens: DepthMap.Lens(focal: Vec2(300, 300), center: Vec2(160, 120), straightening: table)) { _ in 2 }
    let straight = Vec2(290, 30)
    var bent = straight
    for _ in 0..<50 {
      let moved = map.straightened(bent)
      bent = bent + (straight - moved)
    }
    #expect(bent.distance(to: Vec2(160, 120)) < straight.distance(to: Vec2(160, 120)))
    let point = try #require(map.point(at: Vec2(bent.x / 320, bent.y / 240)))
    #expect(abs(point.position.x - (290.0 - 160) / 300 * 2) < 0.001)
    #expect(abs(point.position.y - (30.0 - 120) / 300 * 2) < 0.001)
  }

  @Test func survivesStoring() throws {
    let map = Self.map { 1 + $0.x / 1000 }
    let data = try map.data()
    #expect(data.count < 320 * 240 * 2 + 1000)
    #expect(try DepthMap(data: data) == map)
    #expect(throws: (any Error).self) { try DepthMap(data: data.prefix(1000)) }
  }

  @Test func brokenFilesAreRefusedInsteadOfCrashing() throws {
    struct Fake: Encodable {
      var width = 2
      var height = 2
      var lens = DepthMapTests.lens
      var steps = Data(count: 8)
    }
    func load(_ change: (inout Fake) -> Void) throws -> DepthMap {
      var fake = Fake()
      change(&fake)
      return try DepthMap(data: PropertyListEncoder().encode(fake))
    }
    #expect(try load { _ in }.width == 2)
    for (width, height) in [(Int.max, Int.max), (Int.min, 2), (0, 2), (-2, -2), (3, 2), (1 << 40, 1 << 40)] {
      #expect(throws: (any Error).self) { try load { ($0.width, $0.height) = (width, height) } }
    }
    for value in [Double.nan, .infinity, -.infinity, 1e300] {
      #expect(throws: (any Error).self) { try load { $0.lens.focalX = value } }
      #expect(throws: (any Error).self) { try load { $0.lens.distortionY = value } }
    }
  }

  @Test func impossiblePointsHaveNoDepth() {
    let map = Self.map(lens: .init(focal: Vec2(300, 300), center: Vec2(160, 120), straightening: [0, .nan, .infinity])) { _ in 2 }
    for value in [Double.nan, .infinity, -.infinity, 1e300, -1e300, -0.1, 1.1] {
      #expect(map.point(at: Vec2(value, 0.5)) == nil)
      #expect(map.point(at: Vec2(0.5, value)) == nil)
    }
    #expect(map.length(from: Vec2(0.1, 0.1), to: Vec2(0.9, 0.9)) == nil)
  }

  @Test func refusesImpossibleMaps() {
    #expect(DepthMap(width: 2, height: 2, meters: [1, 1, 1], lens: Self.lens) == nil)
    #expect(DepthMap(width: 1, height: 1, meters: [1], lens: .init(focal: .zero, center: .zero)) == nil)
  }
}
