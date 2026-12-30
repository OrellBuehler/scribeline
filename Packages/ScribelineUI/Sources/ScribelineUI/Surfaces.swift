import SwiftUI

extension View {
  public func card(padding: CGFloat = Space.l) -> some View {
    self
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
  }
}

public struct Callout: View {
  public enum Kind: Sendable {
    case stop, note
  }

  let kind: Kind
  let title: String
  let message: String

  public init(_ kind: Kind, title: String, message: String) {
    self.kind = kind
    self.title = title
    self.message = message
  }

  public var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.m) {
      Image(systemName: kind == .stop ? "hand.raised.fill" : "info.circle")
        .foregroundStyle(kind == .stop ? .laserText : .inkSecondary)
        .accessibilityLabel(kind == .stop ? Text("Stop", bundle: .module) : Text("Note", bundle: .module))
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.headline)
        Text(message)
          .font(.subheadline)
      }
      .foregroundStyle(.ink)
    }
    .padding(Space.l)
    .frame(maxWidth: .infinity, alignment: .leading)
    .fixedSize(horizontal: false, vertical: true)
    .background(
      kind == .stop ? .laserSoft : .sunken,
      in: .rect(cornerRadius: Radius.control, style: .continuous)
    )
    .accessibilityElement(children: .combine)
  }
}
