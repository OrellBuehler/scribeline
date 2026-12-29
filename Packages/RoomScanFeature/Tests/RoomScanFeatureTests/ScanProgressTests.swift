import Foundation
import RoomPlanning
import Testing

@testable import RoomScanFeature

enum Scan {
  static let rectangle = ScannedRoom(surfaces: walls([[0, 0], [4, 0], [4, 3], [0, 3]]))

  static func walls(_ corners: [SIMD2<Float>]) -> [ScannedSurface] {
    corners.indices.map { i in
      let (a, b) = (corners[i], corners[(i + 1) % corners.count])
      let length = ((b - a) * (b - a)).sum().squareRoot()
      let u = (b - a) / length
      let middle = (a + b) / 2
      return ScannedSurface(
        kind: .wall,
        transform: [[u.x, 0, u.y, 0], [0, 1, 0, 0], [-u.y, 0, u.x, 0], [middle.x, 1.25, middle.y, 1]],
        dimensions: [length, 2.5, 0]
      )
    }
  }
}

@MainActor
@Suite struct ScanProgressTests {
  private struct TooHot: Error {}
  private let files = ScanFiles(scan: Data(), model: nil)

  @Test func aCompleteScanBecomesAPlan() {
    let scan = ScanProgress()
    scan.stop()
    #expect(scan.phase == .processing)
    scan.finish(Scan.rectangle, files: files)
    guard case .done(let imported, _) = scan.phase else {
      Issue.record("\(scan.phase)")
      return
    }
    #expect(imported.shape.walls.count == 4)
  }

  @Test func wallsWithoutAnOutlineFail() {
    let scan = ScanProgress()
    scan.stop()
    scan.finish(ScannedRoom(surfaces: Array(Scan.rectangle.surfaces.prefix(1))), files: files)
    guard case .failed = scan.phase else {
      Issue.record("\(scan.phase)")
      return
    }
  }

  @Test func anErrorWithoutWallsEndsTheScan() {
    let scan = ScanProgress()
    scan.stop(because: TooHot())
    guard case .failed = scan.phase else {
      Issue.record("\(scan.phase)")
      return
    }
    scan.finish(Scan.rectangle, files: files)
    guard case .failed = scan.phase else {
      Issue.record("\(scan.phase)")
      return
    }
  }

  @Test func anErrorLateInTheScanKeepsTheWalls() {
    let scan = ScanProgress()
    scan.found = Scan.rectangle
    scan.stop(because: TooHot())
    #expect(scan.phase == .processing)
    #expect(scan.stoppedEarly != nil)
  }
}
