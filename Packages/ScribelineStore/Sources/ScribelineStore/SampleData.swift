import Foundation
import SQLiteData
import ScribelineCore

public enum SampleData {
  public static let floor = Project(id: id(1), name: "Oak floor", kind: .floor, status: .active, createdAt: date)
  public static let wardrobe = Project(id: id(2), name: "Bedroom wardrobe", kind: .wardrobe, createdAt: date)

  public static let livingRoom = Room(
    id: id(10),
    projectID: floor.id,
    name: "Living room",
    shape: RoomShape(
      walls: zip(20..., [(0, 0), (5.2, 0), (5.2, 3.8), (3.1, 3.8), (3.1, 4.6), (0, 4.6)]).map { number, corner in
        Wall(id: id(number), start: RoomPoint(x: .meters(corner.0), y: .meters(corner.1)), height: .meters(2.45))
      },
      openings: [
        Opening(
          id: id(30), wallID: id(20), kind: .window, offset: .meters(1.6), width: .meters(1.8), height: .meters(1.3),
          sillHeight: .meters(0.9)),
        Opening(
          id: id(31), wallID: id(25), kind: .door, offset: .meters(3.4), width: .millimeters(885), height: .meters(2.01)),
      ]
    )
  )

  public static let steps = [
    Step(id: id(40), projectID: floor.id, roomID: livingRoom.id, position: 0, title: "Check the subfloor", completedAt: date),
    Step(id: id(41), projectID: floor.id, roomID: livingRoom.id, position: 1, title: "Lay the underlay"),
    Step(id: id(42), projectID: floor.id, roomID: livingRoom.id, position: 2, title: "Lay the first row"),
    Step(id: id(43), projectID: floor.id, roomID: livingRoom.id, position: 3, title: "Fit the skirting boards"),
  ]

  public static let dependencies = zip(steps.dropFirst(), steps).enumerated().map { index, pair in
    StepDependency(id: id(50 + index), stepID: pair.0.id, requiredStepID: pair.1.id)
  }

  public static let measurements = [
    MeasuredLength(
      id: id(60), projectID: floor.id, roomID: livingRoom.id, label: "Window wall", length: .meters(5.2), source: .laser,
      deviceName: "GLM 50-27 C", measuringEdge: .back, placement: .wallLength(id(20)), measuredAt: date),
    MeasuredLength(
      id: id(61), projectID: floor.id, roomID: livingRoom.id, label: "Left wall", length: .meters(4.6), source: .scan,
      placement: .wallLength(id(25)), measuredAt: date),
  ]

  public static let stepMeasurements = [
    StepMeasurement(id: id(70), stepID: id(42), measurementID: id(60), label: "Length of the first row"),
    StepMeasurement(id: id(71), stepID: id(42), label: "Width of the last row", position: 1),
  ]

  public static func insert(in db: Database) throws {
    try Project.insert { [floor, wardrobe] }.execute(db)
    try Room.insert { livingRoom }.execute(db)
    try Step.insert { steps }.execute(db)
    try StepDependency.insert { dependencies }.execute(db)
    try MeasuredLength.insert { measurements }.execute(db)
    try StepMeasurement.insert { stepMeasurements }.execute(db)
  }

  private static let date = Date(timeIntervalSince1970: 1_798_000_000)

  private static func id(_ number: Int) -> UUID {
    UUID(uuidString: "00000000-0000-0000-0000-\(String(format: "%012d", number))")!
  }
}
