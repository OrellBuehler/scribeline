# Diagnostics

A log that stays on the iPhone until someone shares it from the settings. It has no dependencies, so every package can use it.

```swift
import Diagnostics

Log.scan.info("scan started")
Log.scan.warning("stopped early, 2 walls found", error)
Log.scan.error("scan failed", error)
```

The app calls `Log.start()` first thing. Without that call, as in tests and previews, nothing is written to a file.

## What to log

- `error`: something the user wanted did not work. `warning`: it worked, but not as it should. `info`: steps that help to follow what happened. `debug`: details, such as each message from a laser.
- Pass the error itself. The log then has its type, code, reason and causes.
- Errors in `withErrorReporting` and `reportIssue` are logged by the app, without a call.
- Never log names, notes, addresses or links that the user entered, nor the content of files. Counts, kinds and sizes are fine. File paths, quoted names, mail addresses, iCloud users and everything after the host of a link are removed as a second line of defence, not as the first.

## What is logged without a call

- app version, iPhone model, iOS version, language, free space, heat
- how the last run ended, and each change between active, inactive and background
- low memory, heat, low power mode, camera interruptions
- a screen that does not react for 2 seconds, from the start of the app until it goes to the background
- errors that iOS frameworks such as RoomPlan, ARKit and CloudKit write to the system log. They are copied when the app leaves the screen, when it hangs, and before an export. Many of them are harmless, so the app lists them under "Everything" and not under "Problems". The simulator gives most of them without their text.
- crash and hang reports from iOS. They arrive after the next start, sometimes a day later.

## Files

Each line is written at once, so it survives a crash or a force quit. `Application Support/Diagnostics` keeps the newest 20 files of up to 500 kB each, without a backup. A new run continues the last file until it is full. `LogFiles.export()` joins them into one text file.
