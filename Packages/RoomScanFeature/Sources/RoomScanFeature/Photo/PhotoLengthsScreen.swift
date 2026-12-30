import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct PhotoLengthsScreen: View {
  private enum Content {
    case loading, waiting, broken
    case ready(DepthPicture)
  }

  private let measure: (MeasuredLength) -> AnyView

  @FetchOne private var photo: Photo?
  @FetchAll private var rows: [MeasuredLength]
  @State private var content = Content.loading
  @State private var isDeleting = false
  @State private var failure: String?
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss

  public init(photoID: Photo.ID, @ViewBuilder measure: @escaping (MeasuredLength) -> some View) {
    self.measure = { AnyView(measure($0)) }
    _photo = FetchOne(Photo.find(photoID))
    _rows = FetchAll(MeasuredLength.where { $0.photoID.eq(photoID) }.order(by: \.measuredAt))
  }

  public var body: some View {
    Group {
      if let photo {
        show(photo)
      } else if $photo.isLoading {
        ProgressView()
      } else {
        problem(text("This photo was deleted"), text("Its confirmed lengths are still in your measurements."))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.canvas)
    .navigationTitle(Text("Lengths in the photo", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .secondaryAction) {
        Button(role: .destructive) { isDeleting = true } label: {
          Label { Text("Delete this photo", bundle: .module) } icon: { Image(systemName: "trash") }
        }
        .disabled(photo == nil)
      }
    }
    .confirmationDialog(
      Text("Delete this photo?", bundle: .module), isPresented: $isDeleting, titleVisibility: .visible
    ) {
      Button(role: .destructive) { delete() } label: { Text("Delete the photo", bundle: .module) }
    } message: {
      Text("Its estimates go too. Lengths you measured with a tape or a laser stay.", bundle: .module)
    }
    .failureAlert($failure)
    .task(id: photo) { await load() }
  }

  @ViewBuilder private func show(_ photo: Photo) -> some View {
    switch content {
    case .loading: ProgressView()
    case .waiting:
      problem(text("The photo is still on its way"), text("It was taken on another device and shows here once it has arrived."))
    case .broken: problem(text("This photo cannot be opened"), text("Close it and open it again. If that does not help, take a new one."))
    case .ready(let picture):
      PhotoLengths(photo: photo, picture: picture, rows: rows.notReplaced.filter { PhotoLine($0) != nil }, measure: measure)
    }
  }

  private func problem(_ title: String, _ details: String) -> some View {
    ContentUnavailableView {
      Label { Text(title) } icon: { Image(systemName: "photo") }
    } description: {
      Text(details)
    }
  }

  private func load() async {
    guard let photo else { return }
    while !Task.isCancelled {
      do {
        if let picture = try await DepthPicture.load(photo, from: database) {
          content = .ready(picture)
          return
        }
        content = .waiting
        try await Task.sleep(for: .seconds(5))
      } catch is CancellationError {
        return
      } catch {
        content = .broken
        return
      }
    }
  }

  private func delete() {
    guard let photo else { return }
    do {
      try database.write { try Photo.find(photo.id).delete().execute($0) }
      dismiss()
    } catch {
      failure = error.localizedDescription
    }
  }
}

extension View {
  fileprivate func failureAlert(_ failure: Binding<String?>) -> some View {
    alert(
      Text("This did not work", bundle: .module),
      isPresented: Binding { failure.wrappedValue != nil } set: { if !$0 { failure.wrappedValue = nil } }
    ) {
      Button {} label: { Text("OK", bundle: .module) }
    } message: {
      Text(failure.wrappedValue ?? "")
    }
  }
}

struct DepthPicture: Sendable {
  let image: UIImage
  let depth: DepthMap?

  @concurrent static func load(_ photo: Photo, from database: any DatabaseReader) async throws -> DepthPicture? {
    let files = try await database.read { db in
      (
        image: try StoredFile.data(for: photo.fileID, in: db),
        depth: try photo.depthFileID.flatMap { try StoredFile.data(for: $0, in: db) }
      )
    }
    guard let data = files.image, files.depth != nil || photo.depthFileID == nil else { return nil }
    guard let image = PhotoImage.upright(data, maximumPixelSize: PhotoImage.maximumPixelSize) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    return DepthPicture(image: UIImage(cgImage: image), depth: files.depth.flatMap { try? DepthMap(data: $0) })
  }
}

struct PhotoLengths: View {
  let photo: Photo
  let picture: DepthPicture
  let rows: [MeasuredLength]
  let measure: (MeasuredLength) -> AnyView

  @State private var marking: PhotoMarking?
  @State private var name = ""
  @State private var measured: MeasuredLength?
  @State private var failure: String?
  @Dependency(\.defaultDatabase) private var database

  init(
    photo: Photo, picture: DepthPicture, rows: [MeasuredLength], measure: @escaping (MeasuredLength) -> AnyView,
    marking: PhotoMarking? = nil
  ) {
    self.photo = photo
    self.picture = picture
    self.rows = rows
    self.measure = measure
    _marking = State(initialValue: marking)
  }

  var body: some View {
    VStack(spacing: 0) {
      PhotoCanvas(image: picture.image, rows: rows, value: found.map(value), marking: $marking)
      panel
        .padding(Space.l)
    }
    .background(.canvas)
    .mainActionBar { actions }
    .sheet(item: $measured) { measure($0) }
    .failureAlert($failure)
  }

  private var found: PhotoLength? {
    picture.depth.flatMap { marking?.length(in: $0) }
  }

  private var suggestedName: String { text("Photo length \(rows.count + 1)") }

  @ViewBuilder private var panel: some View {
    if let marking {
      if let found {
        FoundLength(found: found, value: value(found), suggestedName: suggestedName, name: $name)
      } else {
        switch marking.ends.count {
        case 0: Callout(.note, title: text("Tap where the length starts"), message: text("Pinch to zoom in first."))
        case 1: Callout(.note, title: text("Tap where it ends"), message: text("You can still move both ends."))
        default:
          Callout(
            .note,
            title: text("No depth here"),
            message: text("Move the ends a little. Glass, mirrors and very dark things often give no depth.")
          )
        }
      }
    } else if picture.depth == nil {
      Callout(
        .note,
        title: text("You cannot measure in this photo"),
        message: text("It has no depth. Take a new one with an iPhone or iPad that has LiDAR.")
      )
    } else if rows.isEmpty {
      Callout(
        .note,
        title: text("A photo gives estimates"),
        message: text("They are good for planning. Measure with a tape or a laser before you cut.")
      )
    } else {
      ViewThatFits(in: .vertical) {
        list
        ScrollView { list }
      }
      .frame(maxHeight: 260)
    }
  }

  private var list: some View {
    VStack(spacing: 0) {
      ForEach(rows) { row in
        Button { measured = row } label: {
          VStack(alignment: .leading, spacing: 0) {
            MeasurementRow(row.label, value: DimensionValue(row))
            if let doubt = doubt(row) {
              Text(doubt.remark)
                .font(.footnote)
                .foregroundStyle(.inkSecondary)
                .padding(.bottom, Space.s)
            }
          }
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Enter or measure this length", bundle: .module))
        .contextMenu {
          if row.status == .estimated {
            Button(role: .destructive) { delete(row) } label: {
              Label { Text("Delete this length", bundle: .module) } icon: { Image(systemName: "trash") }
            }
          }
        }
        if row.id != rows.last?.id { Divider() }
      }
    }
    .card()
  }

  private func doubt(_ row: MeasuredLength) -> PhotoLength.Doubt? {
    guard row.source == .lidarPhoto, let depth = picture.depth else { return nil }
    return PhotoLine(row)?.length(in: depth, imageSize: Vec2(picture.image.size))?.doubts.first
  }

  @ViewBuilder private var actions: some View {
    if marking != nil {
      Button { keep() } label: { Text("Keep this length", bundle: .module) }
        .disabled(found == nil)
      Button { marking = nil } label: { Text("Cancel", bundle: .module) }
        .buttonStyle(.sideAction)
    } else if picture.depth != nil {
      Button {
        name = ""
        marking = PhotoMarking(imageSize: Vec2(picture.image.size))
      } label: {
        Text("Measure a length", bundle: .module)
      }
    }
  }

  private func value(_ found: PhotoLength) -> DimensionValue {
    DimensionValue(MeasuredLength(projectID: photo.projectID, length: found.length, source: .lidarPhoto))
  }

  private func keep() {
    guard let found, let line = marking?.line else { return }
    let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let row = line.measurement(found.length, label: typed.isEmpty ? suggestedName : typed, on: photo)
    save { try MeasuredLength.insert { row }.execute($0) }
    if failure == nil { marking = nil }
  }

  private func delete(_ row: MeasuredLength) {
    save { try MeasuredLength.find(row.id).delete().execute($0) }
  }

  private func save(_ change: (Database) throws -> Void) {
    do {
      try database.write(change)
    } catch {
      failure = error.localizedDescription
    }
  }
}

private struct FoundLength: View {
  let found: PhotoLength
  let value: DimensionValue
  let suggestedName: String
  @Binding var name: String

  var body: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      HStack {
        DimensionText(value, size: .large)
        Spacer(minLength: Space.s)
        SourceLabel(value)
          .accessibilityHidden(true)
      }
      TextField(text: $name, prompt: Text(verbatim: suggestedName)) { Text("Name", bundle: .module) }
        .frame(minHeight: TouchTarget.minimum)
      if let doubt = found.doubts.first {
        Text(doubt.advice)
          .font(.footnote)
          .foregroundStyle(.inkSecondary)
      }
    }
    .card()
  }
}

extension PhotoLength.Doubt {
  var advice: String {
    switch self {
    case .edge: text("One end sits on an edge. Move it onto the thing you mean.")
    case .far: text("This is more than 5 m away. Step closer for a better estimate.")
    case .short: text("The camera is too coarse for lengths this short. Use a tape.")
    }
  }

  var remark: String {
    switch self {
    case .edge: text("One end sits on an edge")
    case .far: text("More than 5 m away")
    case .short: text("Too short for the camera")
    }
  }
}
