import SQLiteData

extension DatabaseQueue {
  static func plans() throws -> DatabaseQueue {
    let database = try DatabaseQueue()
    try database.write { db in
      for (table, columns) in [
        "projects": "id, name, kind, status, notes, createdAt",
        "storedFiles": "id, projectID, name, contentType, byteCount, addedAt",
        "steps": "id, projectID, roomID, position, title, instructions, notes, warning, completedAt",
        "plans": """
        id, projectID, roomID, title, fileID, kind, pageIndex, pageWidth, pageHeight, scale, scaleCheck, \
        createdAt
        """,
        "planMarkups": "planID PRIMARY KEY, data",
        "planPins": "id, planID, stepID, x, y",
        "measuredLengths": """
        id, projectID, roomID, planID, photoID, replacesID, label, note, length, source, deviceName, \
        measuringEdge, placement, measuredAt
        """,
      ] {
        try db.execute(sql: "CREATE TABLE \(table) (\(columns))")
      }
    }
    return database
  }
}
