import Foundation
import Testing
@testable import RoomPlanning

@Suite struct ScanImporterTests {
  func sorted(_ shape: RoomDraft) -> [Double] {
    shape.walls.indices.map { shape.length(of: $0).rounded() }.sorted()
  }

  @Test func rectangleBecomesAClosedPlan() throws {
    let walls = ScanFixture.walls(ScanFixture.rectangle, bottom: -1200)
    let scan = ScannedRoom(surfaces: walls + [ScanFixture.floor(ScanFixture.rectangle, level: -1200)])
    let result = try ScanImporter.importScan(scan)
    #expect(sorted(result.shape) == [3000, 3000, 4000, 4000])
    #expect(result.notes.isEmpty)
    #expect(Set(result.shape.walls.map(\.id)) == Set(walls.map(\.id)))
    #expect(result.shape.walls.allSatisfy { abs($0.startHeight - 2500) < 1 && $0.isLevel && $0.confirmedLength == nil })
    #expect(Polygon.signedArea(result.shape.corners) > 0)
    #expect(abs(result.shape.bounds.min.x) < 1e-6 && abs(result.shape.bounds.min.y) < 1e-6)
  }

  @Test func wallOrderDirectionAndRotationDoNotMatter() throws {
    var generator = SeededGenerator(state: 3)
    for _ in 0..<300 {
      let angle = Double.random(in: 0...(2 * .pi), using: &generator)
      let turned = ScanFixture.lShape.map { $0.rotated(by: angle) + Vec2(700, -300) }
      var walls: [ScannedSurface] = []
      for i in turned.indices {
        let jitter = { Vec2(Double.random(in: -30...30, using: &generator), Double.random(in: -30...30, using: &generator)) }
        var ends = [turned[i] + jitter(), turned[(i + 1) % turned.count] + jitter()]
        if Bool.random(using: &generator) { ends.reverse() }
        walls.append(ScanFixture.surface(.wall, from: ends[0], to: ends[1], height: 2500))
      }
      walls.shuffle(using: &generator)
      let result = try ScanImporter.importScan(ScannedRoom(surfaces: walls))
      #expect(result.notes.isEmpty)
      for (a, b) in zip(sorted(result.shape), [2000.0, 2000, 2000, 3000, 4000, 5000]) {
        #expect(abs(a - b) < 140)
      }
      #expect(abs(result.shape.area - 16_000_000) < 900_000)
      let direction = result.shape.walls.indices.map { result.shape.direction(of: $0) }
      #expect(direction.allSatisfy { min(abs($0.x), abs($0.y)) < 0.08 })
    }
  }

  @Test func alignmentMapsBothWays() throws {
    let turned = ScanFixture.rectangle.map { $0.rotated(by: 0.4) }
    let result = try ScanImporter.importScan(ScannedRoom(surfaces: ScanFixture.walls(turned)))
    for corner in result.shape.corners {
      let back = result.alignment.toScan(corner)
      #expect(turned.contains { $0.distance(to: back) < 1 })
      #expect(result.alignment.toPlan(back).distance(to: corner) < 1e-6)
    }
  }

  @Test func missingWallIsGuessed() throws {
    let walls = Array(ScanFixture.walls(ScanFixture.rectangle).dropLast())
    let result = try ScanImporter.importScan(ScannedRoom(surfaces: walls))
    #expect(sorted(result.shape) == [3000, 3000, 4000, 4000])
    let guessed = result.shape.walls.filter(\.isGuessed)
    #expect(guessed.count == 1)
    #expect(result.notes == [.guessedWall(guessed[0].id)])
  }

  @Test func blockedCornerIsExtended() throws {
    let c = ScanFixture.rectangle
    let walls = [
      ScanFixture.surface(.wall, from: c[0], to: Vec2(3300, 0), height: 2500),
      ScanFixture.surface(.wall, from: Vec2(4000, 500), to: c[2], height: 2500),
      ScanFixture.surface(.wall, from: c[2], to: c[3], height: 2500),
      ScanFixture.surface(.wall, from: c[3], to: c[0], height: 2500),
    ]
    let result = try ScanImporter.importScan(ScannedRoom(surfaces: walls))
    #expect(sorted(result.shape) == [3000, 3000, 4000, 4000])
    #expect(result.notes.isEmpty)
  }

  @Test func floorOutlineClosesGapsAndKeepsWallIdentity() throws {
    let walls = Array(ScanFixture.walls(ScanFixture.lShape).dropFirst(2))
    let result = try ScanImporter.importScan(
      ScannedRoom(surfaces: walls + [ScanFixture.floor(ScanFixture.lShape)])
    )
    #expect(result.shape.walls.count == 6)
    #expect(result.shape.walls.filter(\.isGuessed).count == 2)
    #expect(Set(walls.map(\.id)).isSubset(of: Set(result.shape.walls.map(\.id))))
  }

  @Test func partitionInsideTheRoomIsLeftOut() throws {
    let partition = ScanFixture.surface(.wall, from: Vec2(2000, 0), to: Vec2(2000, 1200), height: 2500)
    let result = try ScanImporter.importScan(
      ScannedRoom(surfaces: ScanFixture.walls(ScanFixture.rectangle) + [partition])
    )
    #expect(sorted(result.shape) == [3000, 3000, 4000, 4000])
    #expect(result.notes == [.wallsLeftOut(1)])
  }

  @Test func openingsLandOnTheirWall() throws {
    let walls = ScanFixture.walls(ScanFixture.rectangle)
    let door = ScanFixture.surface(
      .door, from: Vec2(1500, 0), to: Vec2(600, 0), bottom: 10, height: 2050, parent: walls[0].id
    )
    let window = ScanFixture.surface(.window, from: Vec2(4000, 800), to: Vec2(4000, 2000), bottom: 900, height: 1200)
    let hole = ScanFixture.surface(
      .opening, from: Vec2(550, 0), to: Vec2(1550, 0), height: 2100, parent: walls[0].id
    )
    let far = ScanFixture.surface(.window, from: Vec2(9000, 9000), to: Vec2(9500, 9000), bottom: 900, height: 1000)
    let result = try ScanImporter.importScan(ScannedRoom(surfaces: walls + [door, window, hole, far]))
    let first = result.shape.walls[result.shape.index(of: walls[0].id)!]
    #expect(first.openings.map(\.kind) == [.door])
    #expect(abs(first.openings[0].offset - 600) < 1)
    #expect(abs(first.openings[0].width - 900) < 1)
    #expect(first.openings[0].sill == 0)
    let second = result.shape.walls[result.shape.index(of: walls[1].id)!]
    #expect(second.openings.map(\.id) == [window.id])
    #expect(abs(second.openings[0].offset - 800) < 1)
    #expect(abs(second.openings[0].sill - 900) < 1)
    #expect(result.notes == [.openingsLeftOut(2)])
  }

  @Test(arguments: [false, true]) func slopedWallKeepsItsProfile(reversed: Bool) throws {
    var walls = ScanFixture.walls(ScanFixture.rectangle, height: 3000)
    let ends = reversed ? [Vec2(4000, 0), Vec2(0, 0)] : [Vec2(0, 0), Vec2(4000, 0)]
    let left: Float = reversed ? 1.5 : -0.5
    let right: Float = reversed ? -0.5 : 1.5
    walls[0] = ScanFixture.surface(
      .wall, from: ends[0], to: ends[1], height: 3000,
      polygon: [[-2, -1.5, 0], [2, -1.5, 0], [2, right, 0], [-2, left, 0]]
    )
    let result = try ScanImporter.importScan(ScannedRoom(surfaces: walls))
    let index = try #require(result.shape.index(of: walls[0].id))
    #expect(abs(result.shape.height(of: index, at: 0) - 1000) < 1)
    #expect(abs(result.shape.height(of: index, at: 2000) - 2000) < 1)
    #expect(abs(result.shape.height(of: index, at: 4000) - 3000) < 1)
    #expect(result.shape.walls[index].heightBreaks.isEmpty)
  }

  @Test func gableKeepsItsPeak() throws {
    var walls = ScanFixture.walls(ScanFixture.rectangle, height: 3000)
    walls[0] = ScanFixture.surface(
      .wall, from: Vec2(0, 0), to: Vec2(4000, 0), height: 3000,
      polygon: [[-2, -1.5, 0], [2, -1.5, 0], [2, 0, 0], [0, 1.5, 0], [-2, 0, 0]]
    )
    let result = try ScanImporter.importScan(ScannedRoom(surfaces: walls))
    let index = try #require(result.shape.index(of: walls[0].id))
    #expect(result.shape.walls[index].heightBreaks.count == 1)
    #expect(abs(result.shape.height(of: index, at: 2000) - 3000) < 1)
    #expect(abs(result.shape.height(of: index, at: 0) - 1500) < 1)
  }

  @Test func scansThatCannotBeLoadedAreRefused() throws {
    func circle(_ count: Int) -> ScannedRoom {
      ScannedRoom(surfaces: ScanFixture.walls((0..<count).map {
        Vec2(angle: 2 * .pi * Double($0) / Double(count)) * 20_000
      }))
    }
    let most = try ScanImporter.importScan(circle(RoomDraft.mostWalls)).shape
    #expect(RoomDraft(shape: most.shape) != nil)
    #expect(throws: ScanImportError.noClosedOutline) { try ScanImporter.importScan(circle(RoomDraft.mostWalls + 1)) }
  }

  @Test func nothingScanned() {
    #expect(throws: ScanImportError.noClosedOutline) {
      try ScanImporter.importScan(ScannedRoom(surfaces: []))
    }
    #expect(throws: ScanImportError.noClosedOutline) {
      try ScanImporter.importScan(ScannedRoom(surfaces: [
        ScanFixture.surface(.wall, from: Vec2(0, 0), to: Vec2(3000, 0), height: 2500),
      ]))
    }
  }

  @Test func adjoiningRoomFallsBackToTheFloor() throws {
    let neighbour = [Vec2(4000, 0), Vec2(9000, 0), Vec2(9000, 3000), Vec2(4000, 3000)]
    let walls = ScanFixture.walls(ScanFixture.rectangle)
      + [0, 1, 2].map { ScanFixture.surface(.wall, from: neighbour[$0], to: neighbour[$0 + 1], height: 2500) }
    let result = try ScanImporter.importScan(
      ScannedRoom(surfaces: walls + [ScanFixture.floor(ScanFixture.rectangle)])
    )
    #expect(sorted(result.shape) == [3000, 3000, 4000, 4000])
    #expect(result.notes == [.wallsLeftOut(3)])
  }
}
