# RoomScanFeature

Scan a room or draw it by hand, correct it with confirmed lengths, and look at it as a plan or in 3D. Take photos with depth and measure in them later.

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
- `PhotoLengthsScreen(photoID: photo.id) { MeasureAgainView($0) }` measures in any photo that has a `depthFileID`. The screen of a room already links to its photos, also before the room has a plan.
- `MeasuredPhotoScreen(room: room) { MeasureAgainView($0) }` takes such a photo. Offer it only where `MeasuredPhotoScreen.isSupported`.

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

## Photos with depth

The photo is stored as an upright JPEG of up to 2400 pixels, and next to it the depth of the LiDAR camera as a binary property list (`DepthMap`): 16 bits per pixel in steps of 1/8 mm, up to 8.19 m, with the focal lengths and the distortion of the lens.

A length is the straight line between two points in space. Its ends are stored in image pixels as `pageLine`, its source is `lidarPhoto`, so it always stays an estimate. The app warns when an end sits on an edge, is more than 5 m away, or when the length is under 10 cm, and repeats the warning next to the kept length.

The screen passed as `measure` gets the estimate that was tapped. The confirmed length it saves must copy `photoID`, `roomID`, `label` and `placement` and set `replacesID` to the estimate, or the photo keeps showing the estimate.

Deleting a photo deletes its estimates. Confirmed lengths stay, without their place in the photo.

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
6. Take a photo with depth in portrait and in landscape. Mark things of a known size at 1, 2 and 4 m, in the middle and near the edges of the photo, and compare with a tape. Do the same for a wall seen at an angle.
7. The depth belongs to the photo: a line that ends on the edge of a door measures the door, not the wall behind it.
8. Turn the phone while the camera is open. The picture stays upright.
9. Leave the app while the camera is open and come back. The picture continues and a photo still works.
10. Zoom into a photo with two fingers, let go of one, then of the other. The picture does not jump.
