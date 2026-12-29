# FloorPlanner

Plans a plank floor for one room: rows, cuts, waste and the number of packs. `FloorPlannerView(roomID:onEditRoom:)` is the whole screen. The app fills `onEditRoom` with the screen that draws or measures the room.

## How packs are counted

Waste is not a fixed percentage. The planner lays every row on the room outline, reuses offcuts, and counts the planks that are opened.

1. The outline shrinks by the gap to the wall.
2. Rows run along the longest wall, across it, or at 45°. If the last row would be too narrow, it shares its width with the first row.
3. An offcut from the end of a row keeps its factory joint only on one side, so it can start a later row but not end one. The other half of a cut starting piece can end a row.
4. Among the starts that keep the laying rules, the planner takes the one that opens the fewest new planks and leaves the next row a valid start.
5. Spare planks are added, and the sum is rounded up to whole packs.

At slanted walls every piece counts with its longest side, so the result is never too low. An overhang up to 1 mm needs no cut. If a row cannot keep the rules, it is laid anyway and listed in `rowsBreakingRules`. `isShaped` marks rows that need trimming along a step or a slanted wall.

Offcuts are counted at full width. Ripped rows are therefore cut to length first and ripped after that, and the cut list says so.

The default rules (10 mm gap, 300 mm joint offset and shortest piece, 50 mm narrowest row) follow common laminate instructions and can be changed on the screen.

## Estimated and confirmed

`RoomShape.outlineStatus(measurements:)` treats an outline as confirmed when tape or laser values match its walls to within 2 mm. One wall that contradicts its value makes the whole outline an estimate. Up to two walls without a value may stay open if they are not parallel, because they follow from the others. This assumes that the corner angles are right, so the cut list asks to hold each piece against the wall. Without a confirmed outline there is no cut list and nothing goes on the shopping list.

## Tests

`swift test` runs the calculation and the model on Linux. The screen is only built for iOS. Set `GALLERY_DIR` to save pictures of it.
