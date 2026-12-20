import SwiftUI

/// The Android tooltip: a small rounded bubble whose beak points at what was tapped.
/// A popover kept as a popover on iPhone draws exactly that.
private struct CalloutBubble: ViewModifier {
    @Binding var isPresented: Bool
    let text: String

    /// Measured on the Android tooltip.
    private static let fill = Color(red: 73 / 255, green: 68 / 255, blue: 88 / 255)

    func body(content: Content) -> some View {
        content.popover(isPresented: $isPresented, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            Text(text)
                .font(.ax(.subheadline, .medium))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: 260)
                .foregroundStyle(.white)
                .presentationCompactAdaptation(.popover)
                .presentationBackground(CalloutBubble.fill)
        }
    }
}

extension View {
    func calloutBubble(isPresented: Binding<Bool>, text: String) -> some View {
        modifier(CalloutBubble(isPresented: isPresented, text: text))
    }
}

/// The red verified seal of the Android app. With `explains` a tap says what it means.
struct VerifiedMark: View {
    var size: CGFloat = 18
    var explains = false
    @State private var showsHint = false

    var body: some View {
        if explains {
            Button { showsHint.toggle() } label: { mark }
                .buttonStyle(.plain)
                .calloutBubble(isPresented: $showsHint, text: "Это официальная, верифицированная страница")
        } else {
            mark
        }
    }

    private var mark: some View {
        Image("Verified").resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityLabel("Подтверждённый профиль")
    }
}
