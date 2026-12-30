import ScribelineCore
import ScribelineUI
import SwiftUI

enum SummaryBlock: View {
  case header(Project, rooms: [Room], checklist: Checklist)
  case heading(String)
  case paragraph(String, isIndented: Bool)
  case step(Step, number: Int, room: String?, measurements: [SummaryMeasurement])
  case photos([UIImage], isIndented: Bool)

  static let photosPerRow = 3
  static let photoSize: CGFloat = 150
  static let indent: CGFloat = 26

  static func blocks(for contents: ProjectContents.Value, images: [Photo.ID: UIImage]) -> [SummaryBlock] {
    guard let project = contents.project else { return [] }
    var blocks: [SummaryBlock] = [.header(project, rooms: contents.rooms, checklist: contents.checklist)]
    blocks += paragraphs(project.notes, isIndented: false)
    blocks += photoRows(contents.resultPhotos, heading: localized("Finished work"), images: images)
    if !contents.checklist.steps.isEmpty {
      blocks.append(.heading(localized("Steps")))
    }
    for (index, step) in contents.checklist.steps.enumerated() {
      blocks.append(
        .step(
          step,
          number: index + 1,
          room: contents.rooms.count > 1 ? contents.room(of: step)?.name : nil,
          measurements: (contents.stepMeasurements[step.id] ?? []).compactMap { item in
            contents.measurement(for: item).map { SummaryMeasurement(label: item.label, value: DimensionValue($0)) }
          }
        )
      )
      blocks += paragraphs(step.notes, isIndented: true)
      blocks += photoRows((contents.photos[step.id] ?? []).filter { !$0.showsResult }, images: images)
    }
    blocks += photoRows(contents.otherPhotos.filter { !$0.showsResult }, heading: localized("Project photos"), images: images)
    return blocks
  }

  private static func photoRows(
    _ photos: [Photo],
    heading: String? = nil,
    images: [Photo.ID: UIImage]
  ) -> [SummaryBlock] {
    guard !photos.isEmpty else { return [] }
    let available = photos.compactMap { images[$0.id] }
    var blocks = heading.map { [SummaryBlock.heading($0)] } ?? []
    for start in stride(from: 0, to: available.count, by: photosPerRow) {
      let row = Array(available[start..<min(start + photosPerRow, available.count)])
      blocks.append(.photos(row, isIndented: heading == nil))
    }
    if available.count < photos.count {
      blocks.append(.paragraph(localized("Photos missing on this device: \(photos.count - available.count)"), isIndented: heading == nil))
    }
    return blocks
  }

  private static func paragraphs(_ text: String, isIndented: Bool) -> [SummaryBlock] {
    text.split(separator: "\n").map { .paragraph(String($0), isIndented: isIndented) }
  }

  var body: some View {
    switch self {
    case let .header(project, rooms, checklist):
      VStack(alignment: .leading, spacing: 6) {
        Text(project.name)
          .font(.system(size: 26, weight: .bold))
          .foregroundStyle(.ink)
        Text(facts(project, rooms: rooms, checklist: checklist))
          .font(.system(size: 11))
          .foregroundStyle(.inkSecondary)
        if !checklist.steps.isEmpty {
          ProgressLine(completed: checklist.completedCount, total: checklist.steps.count)
            .padding(.top, 6)
          Text(localized("\(checklist.completedCount) of \(checklist.steps.count) steps done"))
            .font(.system(size: 11))
            .foregroundStyle(.inkSecondary)
        }
      }
    case let .heading(title):
      Text(title)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.ink)
        .padding(.top, 8)
    case let .paragraph(text, isIndented):
      Text(text)
        .font(.system(size: 11))
        .foregroundStyle(.ink)
        .padding(.leading, isIndented ? Self.indent : 0)
    case let .step(step, number, room, measurements):
      SummaryStep(step: step, number: number, room: room, measurements: measurements)
    case let .photos(images, isIndented):
      HStack(alignment: .top, spacing: 8) {
        ForEach(images.indices, id: \.self) { index in
          let size = images[index].size
          let scale = Self.photoSize / max(size.width, size.height)
          Image(uiImage: images[index])
            .resizable()
            .frame(width: size.width * scale, height: size.height * scale)
        }
      }
      .padding(.leading, isIndented ? Self.indent : 0)
    }
  }

  private func facts(_ project: Project, rooms: [Room], checklist: Checklist) -> String {
    var facts = [project.kind.title, checklist.status(of: project).title]
    if !rooms.isEmpty { facts.append(rooms.map(\.name).formatted(.list(type: .and))) }
    facts.append(localized("Started on \(project.createdAt.formatted(date: .long, time: .omitted))"))
    return facts.joined(separator: " · ")
  }
}

struct SummaryMeasurement {
  let label: String
  let value: DimensionValue

  var text: String {
    let number = value.isConfirmed ? value.number : "≈\u{2009}\(value.number)"
    let source = [value.isConfirmed ? nil : localized("estimated"), value.source].compactMap(\.self).joined(separator: ", ")
    return "\(number)\u{00A0}\(value.unit)" + (source.isEmpty ? "" : " (\(source))")
  }
}

private struct SummaryStep: View {
  let step: Step
  let number: Int
  let room: String?
  let measurements: [SummaryMeasurement]

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Image(systemName: step.isDone ? "checkmark.circle.fill" : "circle")
        .font(.system(size: 13))
        .foregroundStyle(step.isDone ? Color.action : .mark)
        .frame(width: SummaryBlock.indent - 8, alignment: .leading)
      VStack(alignment: .leading, spacing: 3) {
        Text(verbatim: "\(number). \(step.title)")
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.ink)
        if !detail.isEmpty {
          Text(detail)
            .font(.system(size: 10))
            .foregroundStyle(.inkSecondary)
        }
        ForEach(measurements.indices, id: \.self) { index in
          HStack(alignment: .firstTextBaseline) {
            Text(measurements[index].label)
            Spacer(minLength: 12)
            Text(measurements[index].text)
              .fontWeight(.semibold)
              .monospacedDigit()
          }
          .font(.system(size: 11))
          .foregroundStyle(.ink)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private var detail: String {
    [room, step.completedAt.map { localized("Done on \($0.formatted(date: .long, time: .omitted))") } ?? localized("Open")]
      .compactMap(\.self)
      .joined(separator: " · ")
  }
}

struct SummaryFooter: View {
  let name: String
  let page: Int
  let pageCount: Int

  var body: some View {
    HStack {
      Text(verbatim: "\(name) · Scribeline")
        .lineLimit(1)
      Spacer()
      Text(verbatim: "\(page) / \(pageCount)")
        .monospacedDigit()
    }
    .font(.system(size: 9))
    .foregroundStyle(.inkSecondary)
  }
}
