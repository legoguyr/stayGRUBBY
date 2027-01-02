import SwiftUI

/// The app-wide + (owner decision, December 29, 2026): a red circle on its own to the right of the pages, so it
/// reads as an action and never as another page.
///
/// It is drawn over the bar's own Create item instead of replacing it. The bar keeps the space free and stays native,
/// and VoiceOver and Voice Control use that item ("Create"); this circle is the look and the touch target.
struct SGPlusButton: View {
    let action: () -> Void
    /// The keyboard covers the bar but is translucent, so the red would glow through it.
    @State private var keyboardShown = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                // Bar items keep one size at every text size, like the pages beside it.
                .font(.system(size: 25, weight: .bold))
                .foregroundStyle(SGTheme.ColorToken.onAccent)
                .frame(width: Self.diameter, height: Self.diameter)
                .background(SGTheme.ColorToken.buttonAccent, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(SGPlusButtonStyle())
        .accessibilityHidden(true)
        .opacity(keyboardShown ? 0 : 1)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardShown = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardShown = false }
    }

    /// Before iOS 26 the bar is a flat strip and + covers the last of its five equal places. From iOS 26 the pages
    /// float in their own capsule and + covers the separate round place beside it.
    static var floats: Bool { if #available(iOS 26.0, *) { true } else { false } }
    static var diameter: CGFloat { floats ? 62 : 52 }
    static let floatingInset: CGFloat = 21
}

private struct SGPlusButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension View {
    /// Applied once, to the root tab bar.
    func sgPlusButton(action: @escaping () -> Void) -> some View {
        overlay {
            GeometryReader { proxy in
                let size = SGPlusButton.diameter
                // `proxy` ignores the safe area, so its size is the whole screen.
                let x = SGPlusButton.floats
                    ? proxy.size.width - SGPlusButton.floatingInset - size / 2
                    : proxy.size.width * 9 / 10
                let y = SGPlusButton.floats
                    ? proxy.size.height - SGPlusButton.floatingInset - size / 2
                    : proxy.size.height - proxy.safeAreaInsets.bottom - size / 2
                SGPlusButton(action: action).position(x: x, y: y)
            }
            .ignoresSafeArea()
        }
    }
}
