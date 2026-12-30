import Foundation
import SQLiteData
import ScribelineCore

@Table
struct FileContent {
  @Column(primaryKey: true)
  let storedFileID: StoredFile.ID
  var data: Data
}

public func appDatabase(path: String? = nil) throws -> any DatabaseWriter {
  let database = try defaultDatabase(path: path)
  try migrator.migrate(database)
  try database.write { db in
    for trigger in cleanupTriggers {
      try db.execute(sql: trigger)
    }
  }
  return database
}

var migrator: DatabaseMigrator {
  var migrator = DatabaseMigrator()
  migrator.registerMigration("Create tables") { db in
    try db.execute(
      sql: """
        CREATE TABLE "projects" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "name" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "kind" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT 'other',
          "status" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT 'planned',
          "notes" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "createdAt" TEXT NOT NULL,
          "archivedAt" TEXT
        ) STRICT;

        CREATE TABLE "rooms" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "projectID" TEXT NOT NULL REFERENCES "projects"("id") ON DELETE CASCADE,
          "name" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "position" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "shape" TEXT,
          "scanFileID" TEXT,
          "scanModelFileID" TEXT,
          "scannedAt" TEXT
        ) STRICT;
        CREATE INDEX "rooms_projectID" ON "rooms"("projectID");

        CREATE TABLE "steps" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "projectID" TEXT NOT NULL REFERENCES "projects"("id") ON DELETE CASCADE,
          "roomID" TEXT,
          "position" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "title" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "instructions" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "notes" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "warning" TEXT,
          "completedAt" TEXT
        ) STRICT;
        CREATE INDEX "steps_projectID" ON "steps"("projectID");

        CREATE TABLE "stepDependencies" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "stepID" TEXT NOT NULL REFERENCES "steps"("id") ON DELETE CASCADE,
          "requiredStepID" TEXT NOT NULL
        ) STRICT;
        CREATE INDEX "stepDependencies_stepID" ON "stepDependencies"("stepID");

        CREATE TABLE "stepMeasurements" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "stepID" TEXT NOT NULL REFERENCES "steps"("id") ON DELETE CASCADE,
          "measurementID" TEXT,
          "label" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "position" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0
        ) STRICT;
        CREATE INDEX "stepMeasurements_stepID" ON "stepMeasurements"("stepID");

        CREATE TABLE "storedFiles" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "projectID" TEXT NOT NULL REFERENCES "projects"("id") ON DELETE CASCADE,
          "name" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "byteCount" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "addedAt" TEXT NOT NULL
        ) STRICT;
        CREATE INDEX "storedFiles_projectID" ON "storedFiles"("projectID");

        CREATE TABLE "fileContents" (
          "storedFileID" TEXT PRIMARY KEY NOT NULL REFERENCES "storedFiles"("id") ON DELETE CASCADE,
          "data" BLOB NOT NULL
        ) STRICT;

        CREATE TABLE "photos" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "projectID" TEXT NOT NULL REFERENCES "projects"("id") ON DELETE CASCADE,
          "roomID" TEXT,
          "stepID" TEXT,
          "fileID" TEXT NOT NULL,
          "depthFileID" TEXT,
          "caption" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "position" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "takenAt" TEXT NOT NULL,
          "showsResult" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0
        ) STRICT;
        CREATE INDEX "photos_projectID" ON "photos"("projectID");

        CREATE TABLE "measuredLengths" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "projectID" TEXT NOT NULL REFERENCES "projects"("id") ON DELETE CASCADE,
          "roomID" TEXT,
          "planID" TEXT,
          "photoID" TEXT,
          "replacesID" TEXT,
          "label" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "note" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "length" INTEGER NOT NULL,
          "source" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT 'other',
          "deviceName" TEXT,
          "measuringEdge" TEXT,
          "placement" TEXT,
          "measuredAt" TEXT NOT NULL
        ) STRICT;
        CREATE INDEX "measuredLengths_projectID" ON "measuredLengths"("projectID");

        CREATE TABLE "plans" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "projectID" TEXT NOT NULL REFERENCES "projects"("id") ON DELETE CASCADE,
          "roomID" TEXT,
          "title" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "fileID" TEXT NOT NULL,
          "kind" TEXT NOT NULL,
          "pageIndex" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "pageWidth" REAL NOT NULL,
          "pageHeight" REAL NOT NULL,
          "scale" TEXT,
          "scaleCheck" TEXT,
          "createdAt" TEXT NOT NULL
        ) STRICT;
        CREATE INDEX "plans_projectID" ON "plans"("projectID");

        CREATE TABLE "planMarkups" (
          "planID" TEXT PRIMARY KEY NOT NULL REFERENCES "plans"("id") ON DELETE CASCADE,
          "data" BLOB NOT NULL
        ) STRICT;

        CREATE TABLE "planPins" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "planID" TEXT NOT NULL REFERENCES "plans"("id") ON DELETE CASCADE,
          "stepID" TEXT NOT NULL,
          "x" REAL NOT NULL,
          "y" REAL NOT NULL
        ) STRICT;
        CREATE INDEX "planPins_planID" ON "planPins"("planID");

        CREATE TABLE "modelAssets" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "projectID" TEXT NOT NULL REFERENCES "projects"("id") ON DELETE CASCADE,
          "roomID" TEXT,
          "name" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "usdzFileID" TEXT,
          "originalFileIDs" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '[]',
          "width" INTEGER NOT NULL,
          "height" INTEGER NOT NULL,
          "depth" INTEGER NOT NULL,
          "sourceUnit" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT 'meters',
          "upAxis" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT 'y',
          "addedAt" TEXT NOT NULL
        ) STRICT;
        CREATE INDEX "modelAssets_projectID" ON "modelAssets"("projectID");

        CREATE TABLE "parts" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "projectID" TEXT NOT NULL REFERENCES "projects"("id") ON DELETE CASCADE,
          "name" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "material" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "length" INTEGER NOT NULL,
          "width" INTEGER NOT NULL,
          "thickness" INTEGER NOT NULL,
          "quantity" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 1
        ) STRICT;
        CREATE INDEX "parts_projectID" ON "parts"("projectID");

        CREATE TABLE "purchases" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "projectID" TEXT NOT NULL REFERENCES "projects"("id") ON DELETE CASCADE,
          "stepID" TEXT,
          "name" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "quantity" REAL NOT NULL ON CONFLICT REPLACE DEFAULT 1,
          "unit" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "priceInCents" INTEGER,
          "shop" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "purchasedAt" TEXT
        ) STRICT;
        CREATE INDEX "purchases_projectID" ON "purchases"("projectID");

        CREATE TABLE "floorCoverings" (
          "roomID" TEXT PRIMARY KEY NOT NULL REFERENCES "rooms"("id") ON DELETE CASCADE,
          "name" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "boardLength" INTEGER NOT NULL,
          "boardWidth" INTEGER NOT NULL,
          "boardsPerPack" INTEGER NOT NULL,
          "direction" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT 'lengthwise',
          "wallGap" INTEGER NOT NULL,
          "minimumJointOffset" INTEGER NOT NULL,
          "minimumPieceLength" INTEGER NOT NULL,
          "minimumRowWidth" INTEGER NOT NULL,
          "reservePercent" INTEGER NOT NULL,
          "purchaseID" TEXT
        ) STRICT;
        """
    )
  }
  migrator.registerMigration("Add product details to purchases") { db in
    try db.execute(
      sql: """
        ALTER TABLE "purchases" ADD COLUMN "purchasedQuantity" REAL NOT NULL ON CONFLICT REPLACE DEFAULT 0;
        ALTER TABLE "purchases" ADD COLUMN "link" TEXT;
        ALTER TABLE "purchases" ADD COLUMN "barcode" TEXT;
        ALTER TABLE "purchases" ADD COLUMN "brand" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '';
        ALTER TABLE "purchases" ADD COLUMN "articleNumber" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '';
        ALTER TABLE "purchases" ADD COLUMN "details" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '';
        ALTER TABLE "purchases" ADD COLUMN "currency" TEXT;
        ALTER TABLE "purchases" ADD COLUMN "imageFileID" TEXT;
        """
    )
  }
  return migrator
}

private let cleanupTriggers = [
  """
  CREATE TEMPORARY TRIGGER "clean_up_after_room" AFTER DELETE ON "rooms" BEGIN
    UPDATE "steps" SET "roomID" = NULL WHERE "roomID" = OLD."id";
    UPDATE "photos" SET "roomID" = NULL WHERE "roomID" = OLD."id";
    UPDATE "measuredLengths" SET "roomID" = NULL,
      "placement" = CASE WHEN json_extract("placement", '$.kind') = 'pageLine' THEN "placement" END
    WHERE "roomID" = OLD."id";
    UPDATE "plans" SET "roomID" = NULL WHERE "roomID" = OLD."id";
    UPDATE "modelAssets" SET "roomID" = NULL WHERE "roomID" = OLD."id";
    DELETE FROM "storedFiles" WHERE "id" IN (OLD."scanFileID", OLD."scanModelFileID");
  END
  """,
  """
  CREATE TEMPORARY TRIGGER "clean_up_after_rescan" AFTER UPDATE OF "scanFileID", "scanModelFileID" ON "rooms" BEGIN
    DELETE FROM "storedFiles"
    WHERE "id" IN (OLD."scanFileID", OLD."scanModelFileID")
    AND "id" IS NOT NEW."scanFileID" AND "id" IS NOT NEW."scanModelFileID";
  END
  """,
  """
  CREATE TEMPORARY TRIGGER "clean_up_after_step" AFTER DELETE ON "steps" BEGIN
    DELETE FROM "stepDependencies" WHERE "requiredStepID" = OLD."id";
    DELETE FROM "planPins" WHERE "stepID" = OLD."id";
    DELETE FROM "photos" WHERE "stepID" = OLD."id";
    UPDATE "purchases" SET "stepID" = NULL WHERE "stepID" = OLD."id";
  END
  """,
  """
  CREATE TEMPORARY TRIGGER "clean_up_after_photo" AFTER DELETE ON "photos" BEGIN
    DELETE FROM "measuredLengths"
    WHERE "photoID" = OLD."id" AND "source" = 'lidarPhoto' AND json_extract("placement", '$.kind') = 'pageLine';
    UPDATE "measuredLengths" SET "photoID" = NULL,
      "placement" = CASE
        WHEN json_extract("placement", '$.kind') = 'pageLine' AND "planID" IS NULL THEN NULL ELSE "placement"
      END
    WHERE "photoID" = OLD."id";
    DELETE FROM "storedFiles" WHERE "id" IN (OLD."fileID", OLD."depthFileID");
  END
  """,
  """
  CREATE TEMPORARY TRIGGER "clean_up_after_measurement" AFTER DELETE ON "measuredLengths" BEGIN
    UPDATE "stepMeasurements" SET "measurementID" = NULL WHERE "measurementID" = OLD."id";
    UPDATE "measuredLengths" SET "replacesID" = OLD."replacesID" WHERE "replacesID" = OLD."id";
  END
  """,
  """
  CREATE TEMPORARY TRIGGER "clean_up_after_purchase" AFTER DELETE ON "purchases" BEGIN
    UPDATE "floorCoverings" SET "purchaseID" = NULL WHERE "purchaseID" = OLD."id";
    DELETE FROM "storedFiles" WHERE "id" = OLD."imageFileID";
  END
  """,
  """
  CREATE TEMPORARY TRIGGER "clean_up_after_product_image" AFTER UPDATE OF "imageFileID" ON "purchases" BEGIN
    DELETE FROM "storedFiles" WHERE "id" = OLD."imageFileID" AND "id" IS NOT NEW."imageFileID";
  END
  """,
  """
  CREATE TEMPORARY TRIGGER "clean_up_after_plan" AFTER DELETE ON "plans" BEGIN
    UPDATE "measuredLengths" SET "planID" = NULL,
      "placement" = CASE WHEN json_extract("placement", '$.kind') = 'pageLine' THEN NULL ELSE "placement" END
    WHERE "planID" = OLD."id";
    DELETE FROM "storedFiles"
    WHERE "id" = OLD."fileID"
    AND NOT EXISTS (SELECT 1 FROM "plans" WHERE "fileID" = OLD."fileID");
  END
  """,
  """
  CREATE TEMPORARY TRIGGER "clean_up_after_model" AFTER DELETE ON "modelAssets" BEGIN
    DELETE FROM "storedFiles"
    WHERE "id" = OLD."usdzFileID"
    OR "id" IN (SELECT lower("value") FROM json_each(OLD."originalFileIDs"));
  END
  """,
  """
  CREATE TEMPORARY TRIGGER "clean_up_after_conversion" AFTER UPDATE OF "usdzFileID" ON "modelAssets" BEGIN
    DELETE FROM "storedFiles"
    WHERE "id" = OLD."usdzFileID" AND "id" IS NOT NEW."usdzFileID"
    AND "id" NOT IN (SELECT lower("value") FROM json_each(NEW."originalFileIDs"));
  END
  """,
]
