# ProjectsFeature

Projects, rooms and checklists: create a project from a template, work through its steps with measurements, photos and notes, and share a summary as PDF.

## In the app

```swift
NavigationStack(path: $path) {
  ProjectsView { project in
    // Rows for the project screen, such as plans, models and the floor planner
  } roomPlan: { shape in
    // Drawing of the room on the card of the current project
  } menu: { project in
    // Buttons for the More menu of the project
  } onCreate: { project in
    path.append(project)
  }
  .navigationDestination(for: Room.self) { … }
  .navigationDestination(for: StepMeasurement.self) { … }
}
```

`ProjectsView` opens `Project` and `Step` values itself, so any feature can link to a step with `NavigationLink(value: step)`. It leaves `Room` and `StepMeasurement` to the app. Taking photos needs `NSCameraUsageDescription`.

## Templates

`Templates` holds the steps for a floor, a door and a wardrobe. `requires` lists what has to be done first, and `warning` stops the person before load-bearing walls, mains electricity, gas, asbestos and similar dangers. When a step with a warning is ready to start, it hides its instructions until the person has confirmed that they read the warning.

Numbers such as gaps and moisture limits are typical values. The maker's instructions win, and a tradesperson has to review the templates before a release.

Creating a project copies the template into its steps, in the language the app has at that moment. Later changes to a template or to the language do not touch existing projects.

The texts are keys like all others, so a changed English text needs its German again in `Localizable.xcstrings`. A test finds the ones that are missing.

## Rules

- The current step is the first open step that waits for nothing.
- A project becomes active with its first finished step and done with its last. Reopening a step or adding one makes it active again. Screens derive the status from the steps, because iCloud can merge steps without updating the stored one.
- Steps that waited for a deleted step wait for what that step waited for.
- A step shows the newest measurement that replaces its linked one.
- An archived project only leaves the list. It keeps its status and everything in it. Adding, finishing or reopening a step brings it back.
- Every photo of a project is in its gallery. `Photo.showsResult` marks the finished work, which comes first in the gallery and in the summary. The newest one is the picture of the project. Photos added to the gallery of a finished project get the mark by themselves.
- Photos are scaled down to 2400 pixels and lose their location data.
