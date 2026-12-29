import SwiftUI

public struct ActionButtonStyle: ButtonStyle {
    let isMain: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(isMain ? .title3.weight(.semibold) : .body.weight(.semibold))
            .foregroundStyle(isMain ? .onAction : .ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Space.xl)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity, minHeight: isMain ? TouchTarget.main : TouchTarget.minimum)
            .background(isMain ? .action : .sunken, in: .capsule)
            .contentShape(.capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

public extension ButtonStyle where Self == ActionButtonStyle {
    static var mainAction: ActionButtonStyle { ActionButtonStyle(isMain: true) }
    static var sideAction: ActionButtonStyle { ActionButtonStyle(isMain: false) }
}

public extension View {
    func mainActionBar(@ViewBuilder content: () -> some View) -> some View {
        safeAreaBar(edge: .bottom) {
            VStack(spacing: Space.s) {
                content()
            }
            .buttonStyle(.mainAction)
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.s)
        }
    }
}
