# RoomScanFeature

Scan a room or draw it by hand, correct it with confirmed lengths, and look at it as a plan or in 3D.

- `RoomPlanning` is the logic without Apple's capture code: scan import, plan geometry, editing, storage and what the plan looks like.
- `RoomScanFeature` holds the screens, the camera and the 3D view.

## In the app

```swift
.navigationDestination(for: Room.self) { room in
  RoomPlanScreen(roomID: room.id) { MeasureAgainView($0) }
}
```

`RoomPlanScreen` calls the closure with the length a person wants to measure and shows the result as a sheet. The sheet saves a new `MeasuredLength` with the same `placement`; the plan follows by itself.

- `keepsRoomsInStep()` on the root view corrects `Room.shape` when a length is confirmed on another screen or arrives through iCloud.
- `PlanThumbnail(room.shape)` draws a small plan for lists.

The camera needs `NSCameraUsageDescription`. Scanning needs LiDAR, everything else works without it, so `arkit` stays out of `UIRequiredDeviceCapabilities`.

## Rules

- A scan gives estimates. Only a tape or a laser confirms a length, and only confirmed lengths are fixed.
- A confirmed length keeps the angles of the walls if the room still closes, and turns walls otherwise. The app says so when a wall turns by more than 5°.
- When confirmed lengths do not fit together, the plan keeps its shape and names the length that does not fit. It tries that length again after every edit.
- A wall next to a confirmed wall cannot be dragged. Splitting or merging walls detaches every confirmed value that is no longer true in the plan. The values stay in the project.
- Estimates from other screens, such as a photo, are kept but never move a wall.
- Walls the scan did not see keep the source "Other" instead of "Room scan".
- Plan coordinates are millimetres, x to the right and y down. Corners run clockwise seen from above. Offsets of doors and windows count from the left corner, seen from inside the room.
- Curved walls become straight lines.

## Files of a scan

Apple's `CapturedRoom` is stored as JSON and as USDZ next to the plan, so a later version can read it again. The plan does not change them.

## To check on an iPhone with LiDAR

The simulator has neither LiDAR nor RoomPlan, and tests on a simulator do not compile `RoomCamera.swift`. Build for a device to check it:

```sh
xcodebuild build -scheme RoomScanFeature-Package -destination generic/platform=iOS -skipMacroValidation
```

None of this has run on a device yet.

1. Scan three rooms: a rectangle, an L-shape, and one with a sloped ceiling or a niche. Compare walls, doors, windows and heights with a tape.
2. The plan is not mirrored, and doors sit at the right end of the wall.
3. The card at the bottom does not cover the hints that Apple shows during the scan, and Cancel is readable over the camera in light and dark mode.
4. Leaving the app or a phone call during a scan ends in a plan or a clear message.
5. A room with a gap in the outline and a room with a curved wall show the notes in the review.
