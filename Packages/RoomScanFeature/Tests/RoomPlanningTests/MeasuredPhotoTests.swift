import Foundation
import ScribelineStore
import Testing

@testable import RoomPlanning

@Suite struct MeasuredPhotoTests {
  private let map = DepthMapTests.map { _ in 2 }

  @Test func keepsThePhotoItsDepthAndItsLengths() throws {
    let database = try appDatabase()
    try database.write { db in
      try SampleData.insert(in: db)
      let photo = try PhotoShot(image: Data([1, 2, 3]), depth: map).save(to: SampleData.livingRoom, in: db)
      let depthFile = try #require(try Photo.find(photo.id).fetchOne(db)?.depthFileID)
      let stored = try DepthMap(data: #require(try StoredFile.data(for: depthFile, in: db)))
      #expect(stored == map)

      var marking = PhotoMarking(imageSize: Vec2(2400, 1800))
      marking.place(Vec2(480, 900))
      marking.place(Vec2(1920, 900))
      let line = try #require(marking.line)
      let length = try #require(marking.length(in: stored)).length
      #expect(abs(length.meters - 0.6 * 320 / 300 * 2) < 0.001)
      let row = line.measurement(length, label: "Niche", on: photo)
      try MeasuredLength.insert { row }.execute(db)
      let loaded = try #require(try MeasuredLength.find(row.id).fetchOne(db))
      #expect(loaded.status == .estimated)
      #expect(loaded.photoID == photo.id)
      #expect(PhotoLine(loaded) == line)
    }
  }

  @Test func tapsPlaceBothEndsThenMoveTheNearest() {
    var marking = PhotoMarking(imageSize: Vec2(400, 300))
    #expect(marking.length(in: map) == nil)
    marking.place(Vec2(50, 100))
    #expect(marking.line == nil)
    marking.place(Vec2(60, 100))
    marking.place(Vec2(300, 100))
    #expect(marking.ends == [Vec2(50, 100), Vec2(300, 100)])
    marking.move(0, to: Vec2(-20, 900))
    #expect(marking.ends[0] == Vec2(0, 299))
    #expect(marking.nearestEnd(to: Vec2(310, 100), within: 20) == 1)
    #expect(marking.nearestEnd(to: Vec2(150, 100), within: 20) == nil)
  }

  @Test func lengthsWithoutAPhotoHaveNoLine() {
    let placement = MeasurementPlacement.pageLine(from: PagePoint(x: 0, y: 0), to: PagePoint(x: 1, y: 1))
    #expect(PhotoLine(MeasuredLength(projectID: UUID(), length: .meters(1), source: .plan, placement: placement)) == nil)
  }

  @Test func aPhotoLengthNeverMovesTheRoom() throws {
    let photo = Photo(projectID: SampleData.floor.id, roomID: SampleData.livingRoom.id, fileID: UUID())
    let row = PhotoLine(start: .zero, end: Vec2(1, 1))
      .measurement(.meters(3), label: "", on: photo)
    let without = try #require(RoomPlanState(room: SampleData.livingRoom, measurements: SampleData.measurements))
    let with = try #require(RoomPlanState(room: SampleData.livingRoom, measurements: SampleData.measurements + [row]))
    #expect(with.draft == without.draft)
    #expect(with.measurements.contains(row))
  }

  @Test func deletingAPhotoOnlyDeletesItsOwnEstimates() throws {
    let database = try appDatabase()
    try database.write { db in
      try SampleData.insert(in: db)
      let shot = PhotoShot(image: Data([1]), depth: map)
      let photo = try shot.save(to: SampleData.livingRoom, in: db)
      let other = try shot.save(to: SampleData.livingRoom, in: db)
      let line = PhotoLine(start: .zero, end: Vec2(1, 1))
      let estimate = line.measurement(.meters(3), label: "", on: photo)
      let elsewhere = line.measurement(.meters(3), label: "", on: other)
      var confirmed = line.measurement(.meters(3), label: "", on: photo)
      confirmed.source = .tape
      let typed = MeasuredLength(projectID: photo.projectID, photoID: photo.id, length: .meters(3), source: .other)
      try MeasuredLength.insert { [estimate, elsewhere, confirmed, typed] }.execute(db)

      try Photo.find(photo.id).delete().execute(db)
      #expect(try Photo.fetchAll(db).contains { $0.id == other.id })
      #expect(try Photo.find(photo.id).fetchOne(db) == nil)
      #expect(try StoredFile.find(photo.fileID).fetchOne(db) == nil)
      let left = try MeasuredLength.where { $0.id.in([estimate.id, elsewhere.id, confirmed.id, typed.id]) }.fetchAll(db)
      #expect(Set(left.map(\.id)) == [elsewhere.id, confirmed.id, typed.id])
    }
  }

  @Test func onlyNewestLengthsAreShown() {
    let first = MeasuredLength(projectID: UUID(), length: .meters(1), source: .lidarPhoto)
    let second = MeasuredLength(projectID: first.projectID, replacesID: first.id, length: .meters(1.01), source: .tape)
    #expect([first, second].notReplaced == [second])
  }
}
