import SwiftUI

public struct ActionButtonStyle: ButtonStyle {
  let isMain: Bool
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var labelColor: Color {
    guard isEnabled else { return .inkSecondary }
    return isMain ? .onAction : .ink
  }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(isMain ? .title3.weight(.semibold) : .body.weight(.semibold))
      .foregroundStyle(labelColor)
      .multilineTextAlignment(.center)
      .padding(.horizontal, Space.xl)
      .padding(.vertical, Space.s)
      .frame(maxWidth: .infinity, minHeight: isMain ? TouchTarget.main : TouchTarget.minimum)
      .fixedSize(horizontal: false, vertical: true)
      .background(isMain && isEnabled ? .action : .sunken, in: .capsule)
      .contentShape(.capsule)
      .opacity(configuration.isPressed ? 0.8 : 1)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
      .animation(.snappy(duration: 0.15), value: configuration.isPressed)
  }
}

extension ButtonStyle where Self == ActionButtonStyle {
  public static var mainAction: ActionButtonStyle { ActionButtonStyle(isMain: true) }
  public static var sideAction: ActionButtonStyle { ActionButtonStyle(isMain: false) }
}

extension View {
  public func mainActionBar(@ViewBuilder content: () -> some View) -> some View {
    scrollEdgeEffectStyle(.soft, for: .bottom).safeAreaBar(edge: .bottom) {
      VStack(spacing: Space.s) {
        content()
      }
      .buttonStyle(.mainAction)
      .padding(.horizontal, Space.l)
      .padding(.vertical, Space.s)
    }
  }
}
